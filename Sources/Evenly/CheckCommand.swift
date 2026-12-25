import AppKit
import EvenlyCore

/// `Evenly check`: the same check on saved pictures or on a running app. Ends with 1 when there is a
/// fault, so a script can stop on it, and with 2 when something could not be measured.
struct CheckCommand {
    private static let usage = """
        Usage: Evenly check [--scale <pixels per point>] [--all] [--json] [--against earlier.json]
                            [--ignore ignored.json] picture.png …
               Evenly check --app <name or process id> [--all] [--json] [--against earlier.json]
                            [--ignore ignored.json]
        """

    private struct Failure: Error {
        let reason: String

        init(_ reason: String) { self.reason = reason }
    }

    /// Nil when the pictures say it themselves.
    private var scale: Double?
    private var showsSuspects = false
    private var isJSON = false
    private var asksForHelp = false
    private var app: String?
    private var earlier: String?
    private var ignored: String?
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
        do {
            if let earlier { before = try read(earlier) }
            let list = try ignored.map(readIgnored)
            if let app {
                let running = try runningApp(app)
                ignoring = list?.apps[running.bundleIdentifier ?? running.localizedName ?? ""] ?? []
                let (scan, isStill) = try await still(running, ignoring)
                shots = scan.shots
                live = scan
                if !isStill {
                    complain("The boxes in \(running.localizedName ?? app) kept moving, so the gaps may be of a moment. Run this again")
                    status = 2
                }
            } else {
                // A picture does not say what app it is of.
                ignoring = list?.apps.sorted { $0.key < $1.key }.flatMap(\.value) ?? []
            }
        } catch {
            complain((error as? Failure)?.reason ?? error.localizedDescription)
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

        let isPlain = !isJSON && before == nil && app == nil && ignoring.isEmpty
        var scan: Scan
        if let live { scan = live } else { scan = await Scan(shots, ignoring: ignoring) }
        if !isPlain {
            // The system prepares its text reader once for each new copy of a program.
            let note = Task {
                try await Task.sleep(for: .seconds(3))
                complain("Reading the words in the picture. The first time after an install takes a few minutes.")
            }
            scan = await scan.withText(since: before)
            note.cancel()
            guard scan.hasWords || (before == nil && !isJSON && ignoring.isEmpty) else {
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
        if meant > 0 { complain("\(meant) ignored") }
        let isRight = if let comparison = scan.comparison { show(comparison, scan) } else { show(scan) }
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
        return scan.certain.isEmpty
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
        guard let file = ScanFile(data) else { throw Failure("\(path) was not made by this version of Evenly check --json") }
        return file
    }

    private func readIgnored(_ path: String) throws -> IgnoreFile {
        guard let data = FileManager.default.contents(atPath: path) else { throw Failure("Cannot read \(path)") }
        guard let file = IgnoreFile(data) else { throw Failure("\(path) is no list of ignored gaps that Evenly can read") }
        return file
    }

    private func runningApp(_ name: String) throws -> NSRunningApplication {
        guard !hasOwnPermission else { throw Failure("Run this command from a terminal") }
        let running = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy != .prohibited && $0.processIdentifier != getpid()
        }
        let fitting = running.filter { app in
            if let process = pid_t(name) { return app.processIdentifier == process }
            return app.bundleIdentifier == name || app.localizedName?.caseInsensitiveCompare(name) == .orderedSame
        }
        guard let app = fitting.first else { throw Failure("No running app is called \(name)") }
        guard fitting.count == 1 else {
            let list = fitting.map { "\($0.processIdentifier)" }.joined(separator: ", ")
            throw Failure("\(fitting.count) running apps are called \(name). Use one of these process ids: \(list)")
        }
        return app
    }

    /// The windows as they are once two scans in a row measure the same, as an app that was just opened
    /// may still move its boxes, or have no window yet. False when they went on for three seconds.
    private func still(_ app: NSRunningApplication, _ ignoring: [Ignored]) async throws -> (Scan, Bool) {
        guard CGPreflightScreenCaptureAccess() else {
            throw Failure("Screen recording is off for the app that runs this command. "
                + "Turn it on in System Settings, Privacy & Security, Screen & System Audio Recording, then reopen that app.")
        }
        let end = ContinuousClock.now + .seconds(3)
        var last = await scan(app, ignoring)
        repeat {
            try await Task.sleep(for: .milliseconds(150))
            let next = await scan(app, ignoring)
            if let before = try? last.get(), let now = try? next.get(), now.measures(sameAs: before) { return (now, true) }
            last = next
        } while ContinuousClock.now < end
        return (try last.get(), false)
    }

    /// A window may close while its picture is taken.
    private func scan(_ app: NSRunningApplication, _ ignoring: [Ignored]) async -> Result<Scan, any Error> {
        do {
            return .success(await Scan(try await windows(of: app), ignoring: ignoring))
        } catch {
            return .failure(error)
        }
    }

    private func windows(of app: NSRunningApplication) async throws -> [WindowShot] {
        let shots = try await WindowCapture.shots(of: app.processIdentifier)
        guard !shots.isEmpty else { throw Failure("\(app.localizedName ?? "The app") has no window on the screen") }
        return shots
    }

    /// Whether macOS asks for Evenly's permission and not for that of the program that runs this, as
    /// when it was opened as an app. Whoever did so could read windows it may not see itself.
    private var hasOwnPermission: Bool {
        typealias Responsible = @convention(c) (pid_t) -> pid_t
        // No header has it, and without it only the plain way of opening an app is seen.
        guard let found = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid")
        else { return getppid() == 1 }
        return unsafeBitCast(found, to: Responsible.self)(getpid()) == getpid()
    }

    private func complain(_ text: String) {
        FileHandle.standardError.write(Data("\(text)\n".utf8))
    }
}
