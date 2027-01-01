import AppKit
import EvenlyCore

/// `evenly check`: the same check on saved pictures or on a running app. Ends with 1 when there is a
/// fault, so a script can stop on it, and with 2 when something could not be measured.
struct CheckCommand {
    private static let usage = """
        Usage: evenly check [--scale <pixels per point>] [--all] [--json] [--against earlier.json]
                            [--ignore ignored.json] picture.png …
               evenly check --app <name or process id> [--all] [--json] [--against earlier.json]
                            [--accepted accepted.json] [--ignore ignored.json]
        """

    /// Nil when the pictures say it themselves.
    private var scale: Double?
    private var showsSuspects = false
    private var isJSON = false
    private var asksForHelp = false
    private var app: String?
    private var earlier: String?
    private var ignored: String?
    private var accepted: String?
    private var paths: [String] = []
    private var mistake: String?

    init(_ arguments: some Sequence<String>) {
        do {
            try read(Array(arguments))
        } catch {
            mistake = (error as? Failure)?.reason
        }
    }

    private mutating func read(_ arguments: [String]) throws {
        var rest = arguments[...]
        while let argument = rest.popFirst() {
            // After it every word is a picture, also one that starts with a dash.
            if argument == "--" { paths += rest; break }
            guard argument.hasPrefix("-"), argument != "-" else { paths.append(argument); continue }
            let parts = argument.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            func value() throws -> String {
                let value = parts.count == 2 ? parts[1] : rest.popFirst() ?? ""
                guard !value.isEmpty, parts.count == 2 || !value.hasPrefix("--") else { throw Failure("\(parts[0]) needs a value") }
                return value
            }
            switch parts[0] {
            case "--scale":
                // No screen has more than a few pixels for each point.
                guard let number = Double(try value()), (0.5...8).contains(number) else { throw Failure("--scale is a number from 0.5 to 8") }
                scale = number
            case "--app": app = try value()
            case "--against": earlier = try value()
            case "--ignore": ignored = try value()
            case "--accepted": accepted = try value()
            case _ where parts.count == 2: throw Failure("\(argument) is no option of this command")
            case "--all": showsSuspects = true
            case "--json": isJSON = true
            case "--help", "-h": asksForHelp = true
            default: throw Failure("\(argument) is no option of this command")
            }
        }
        guard !asksForHelp else { return }
        if app == nil, paths.isEmpty { throw Failure("Name a picture, or an app with --app") }
        if app != nil, !paths.isEmpty { throw Failure("Measure either an app or pictures") }
        if earlier != nil, accepted != nil { throw Failure("Compare with either --against or --accepted") }
        // The pages in the file are known by the titles of their windows, which a picture does not have.
        if accepted != nil, app == nil { throw Failure("--accepted is for an app") }
        if app != nil, scale != nil { throw Failure("--scale is for pictures. The scale of an app is known") }
    }

    func run() async -> Int32 {
        if asksForHelp { print(Self.usage); return 0 }
        if let mistake {
            complain("\(mistake)\n\n\(Self.usage)")
            return 2
        }
        var status: Int32 = 0
        var shots: [WindowShot] = []
        var live: Scan?
        var before: ScanFile?
        var ignoring: [Ignored] = []
        var known: AcceptedFile?
        var steps: [Double] = []
        do {
            if let earlier { before = try read(earlier) }
            let list = try ignored.map(readIgnored)
            known = try accepted.map(readAccepted)
            // An earlier scan is compared by the steps it was made with.
            var project: Project?
            if before == nil {
                do { project = try Project(at: URL(filePath: FileManager.default.currentDirectoryPath)) } catch {
                    complain("\(Failure.reason(of: error)), so no steps count")
                }
            }
            steps = before.map { $0.steps ?? [] } ?? project?.config.steps ?? []
            if let app {
                let running = try RunningApp(named: app)
                if let project, !running.isCalled(project.config.app) { steps = [] }
                ignoring = list?.apps[running.id] ?? []
                let (scan, isStill) = try await running.scan(ignoring: ignoring, steps: steps)
                shots = scan.shots
                live = scan
                if !isStill {
                    complain("The boxes in \(running.name) kept moving, so the gaps may be of a moment. Run this again")
                    status = 2
                }
            } else {
                // A picture does not say what app it is of.
                ignoring = list?.apps.sorted { $0.key < $1.key }.flatMap(\.value) ?? []
            }
        } catch {
            complain(Failure.reason(of: error))
            return 2
        }
        for (index, path) in paths.enumerated() {
            guard let source = CGImageSourceCreateWithURL(URL(filePath: path) as CFURL, nil),
                let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
            else {
                complain("Cannot read \(path)")
                status = 2
                continue
            }
            guard let scale = scale ?? Self.scale(of: source) else {
                complain("\(path) does not say how many pixels a point has. Add --scale 2, or --scale 1 for a screen that is not Retina")
                status = 2
                continue
            }
            // Next to each other, as a window hides what is under it.
            let size = CGSize(width: Double(image.width) / scale, height: Double(image.height) / scale)
            let left = shots.last.map { $0.frame.maxX } ?? 0
            shots.append(WindowShot(
                id: CGWindowID(index), title: path, frame: CGRect(origin: CGPoint(x: left, y: 0), size: size),
                image: image, scale: scale))
        }

        guard !shots.isEmpty else { return 2 }

        let isPlain = !isJSON && before == nil && known == nil && app == nil && ignoring.isEmpty
        var scan: Scan
        if let live { scan = live } else { scan = await Scan(shots, ignoring: ignoring, steps: steps) }
        if !isPlain {
            // What is out of date and what page it is are told by the words of every box.
            scan = await scan.withTextAndNote(since: before, all: known != nil || !ignoring.isEmpty)
            guard scan.hasWords || (before == nil && known == nil && !isJSON && ignoring.isEmpty) else {
                complain("The words in the picture could not be read, so its boxes cannot be told apart. Run this again.")
                return 2
            }
        }
        if isJSON {
            guard let data = try? scan.file.encoded() else { return 2 }
            FileHandle.standardOutput.write(data + Data("\n".utf8))
        }
        for (shot, count) in zip(scan.shots, scan.boxCounts) where count == 0 {
            complain("\(name(shot.title)): no box near the edge of another was found, so nothing was measured")
            // A popup of an app may be only words.
            if app == nil || scan.boxCount == 0 { status = 2 }
        }
        if scan.boxCount > 0 { complain("Checked \(scan.boxCount) \(scan.boxCount == 1 ? "box" : "boxes")") }
        let meant = scan.ignored.reduce(0) { $0 + $1.marks.count }
        if meant > 0 { complain("\(meant) ignored" + reasons(ignoring, scan)) }
        let still = scan.ignored.flatMap(\.entries)
        for item in ignoring where !still.contains(where: item.fits) {
            guard let window = scan.windows.first(where: item.isOutdated) else { continue }
            complain("“\(item.text ?? "")” \(item.width.short)×\(item.height.short) is ignored, and in \(name(window.picture)) it has no such gap now. If it was fixed, that entry may go")
        }
        let isRight = if let known { show(scan, known) } else if let comparison = scan.comparison { show(comparison, scan) } else { show(scan) }
        return isRight ? status : max(status, 1)
    }

    /// A Retina screenshot says 144 dots per inch, as two pixels make a point. Other numbers are what
    /// programs write when they do not know, or are for paper. A wrong guess hides faults.
    private static func scale(of source: CGImageSource) -> Double? {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        guard let across = properties?[kCGImagePropertyDPIWidth] as? Double, across == properties?[kCGImagePropertyDPIHeight] as? Double
        else { return nil }
        return [2.0, 3].first { abs(across - $0 * 72) < 1 }
    }

    /// Prints what is wrong. True when nothing is.
    private func show(_ scan: Scan) -> Bool {
        if !isJSON {
            for (picture, entries) in zip(scan.shots, scan.file.pictures) {
                for entry in entries.findings where entry.isIgnored != true && (entry.isCertain || showsSuspects) {
                    print("\(name(picture.title)): \(entry.isCertain ? "uneven" : "suspect"): \(line(entry))")
                }
            }
        }
        let off = scan.offSteps.reduce(0) { $0 + $1.marks.count }
        if off > 0, !showsSuspects, !isJSON { complain("\(off) even \(off == 1 ? "gap is" : "gaps are") none of the steps of the project. Add --all to see \(off == 1 ? "it" : "them")") }
        return scan.certain.isEmpty
    }

    /// Why gaps are ignored, as far as it was written down.
    private func reasons(_ ignoring: [Ignored], _ scan: Scan) -> String {
        let entries = scan.ignored.flatMap(\.entries)
        let reasons = ignoring.filter { item in entries.contains(where: item.fits) }.compactMap(\.reason)
        return reasons.isEmpty ? "" : ": " + Set(reasons).sorted().joined(separator: "; ")
    }

    /// Prints what is new or worse on the pages that were accepted, and what is wrong on others. True
    /// when nothing is new.
    private func show(_ scan: Scan, _ known: AcceptedFile) -> Bool {
        let (new, told, unknown) = scan.judged(by: known)
        if !isJSON {
            for (word, issues) in [("new", new), ("not accepted yet", told)] {
                for mark in issues.flatMap(\.marks) {
                    let title = scan.shots.first { $0.id == mark.window }?.title ?? ""
                    print("\(name(title)): \(word): \(line(ScanFile.Entry(mark.finding, text: mark.text)))")
                }
            }
        }
        for index in unknown { complain("\(name(scan.shots[index].title)): this page was never accepted, so nothing on it counts") }
        complain("\(new.reduce(0) { $0 + $1.marks.count }) new")
        return new.isEmpty
    }

    /// Prints what became of each earlier fault, and what is new. True when all of them are fixed and
    /// nothing is new.
    private func show(_ comparison: Comparison, _ scan: Scan) -> Bool {
        let past = comparison.shown(suspects: showsSuspects, scan)
        let new = comparison.shownNew(suspects: showsSuspects, scan)
        if !isJSON {
            for item in past {
                print("\(name(item.picture)): \(item.fate.rawValue): \(line(item.entry))")
            }
            for (place, entry) in new {
                print("\(name(scan.shots[place.window].title)): new: \(line(entry))")
            }
        }
        // With --json the document is all there is on the output.
        let counts = comparison.counts(suspects: showsSuspects, scan)
        for item in comparison.resized {
            complain("\(name(item.picture)) was \(item.was.width.short)×\(item.was.height.short) and is "
                + "\(item.now.width.short)×\(item.now.height.short) now, so its page may be laid out in another way")
        }
        if isJSON { complain(counts) } else { print(counts) }
        return comparison.isProven(suspects: showsSuspects, scan)
    }

    /// The path of a picture, or the title of a window, which may say anything.
    private func name(_ title: String) -> String {
        app == nil ? title : title.isEmpty ? "The window" : "“\(title)”"
    }

    private func line(_ entry: ScanFile.Entry) -> String {
        let finding = entry.finding
        let text = entry.text.map { "“\($0)”, " } ?? ""
        return "\(text)\(finding.place): \(finding.measured). \(finding.advice)"
    }

    private func read(_ path: String) throws -> ScanFile {
        guard let data = FileManager.default.contents(atPath: path) else { throw Failure("Cannot read \(path)") }
        guard let file = ScanFile(data) else { throw Failure("\(path) was not made by this version of evenly check --json") }
        return file
    }

    private func readAccepted(_ path: String) throws -> AcceptedFile {
        guard let data = FileManager.default.contents(atPath: path) else { throw Failure("Cannot read \(path)") }
        guard let file = AcceptedFile(data) else { throw Failure("\(path) was not made by this version of evenly accept") }
        return file
    }

    private func readIgnored(_ path: String) throws -> IgnoreFile {
        guard let data = FileManager.default.contents(atPath: path) else { throw Failure("Cannot read \(path)") }
        guard let file = IgnoreFile(data) else { throw Failure("\(path) is no list of ignored gaps that Evenly can read") }
        return file
    }
}
