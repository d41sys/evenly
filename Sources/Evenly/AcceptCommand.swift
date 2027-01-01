import EvenlyCore
import Foundation

/// `evenly accept`: takes the page that is in sight as it is, so that only new faults on it count.
struct AcceptCommand {
    static let usage = """
        Usage: evenly accept [--app <name or process id>]
               Takes the page in sight as it is, into .evenly/accepted.json. Run it once for each page.
        """

    let arguments: [String]

    func run() async -> Int32 {
        do {
            var options = try Options(arguments, of: ["--app"])
            let folder = URL(filePath: FileManager.default.currentDirectoryPath), project = try Project(at: folder)
            guard let name = options.values.removeValue(forKey: "--app") ?? project?.config.app else { throw Failure("Name the app with --app\n\n\(Self.usage)") }
            let root = project?.root ?? folder, file = Project.acceptedFile(in: root)
            var accepted = AcceptedFile()
            if let data = try? Data(contentsOf: file) {
                guard let known = AcceptedFile(data) else { throw Failure("Evenly cannot read \(file.path(percentEncoded: false)), so nothing was written") }
                accepted = known
            }
            let app = try RunningApp(named: name)
            let (still, isStill) = try await app.scan(ignoring: IgnoreStore().content.apps[app.id] ?? [])
            guard isStill else { throw Failure("The boxes in \(app.name) kept moving. Run this again when they stand still") }
            let scan = await still.withTextAndNote(all: true)
            guard scan.hasWords else { throw Failure("The words in the window could not be read. Run this again") }
            guard scan.boxCount > 0 else { throw Failure("No box near the edge of another was found, so there is nothing to accept") }
            for (index, (picture, window)) in zip(scan.file.pictures, scan.windows).enumerated() where scan.boxCounts[index] > 0 {
                accepted.accept(picture, window)
                let count = picture.findings.count { $0.isCertain && $0.isIgnored != true }
                print("“\(picture.picture)”: \(picture.boxes) boxes, \(count) uneven \(count == 1 ? "gap" : "gaps")")
            }
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try accepted.encoded().write(to: file, options: .atomic)
            print("\(accepted.pages.count) \(accepted.pages.count == 1 ? "page" : "pages") in \(file.path(percentEncoded: false))")
            return 0
        } catch {
            complain(Failure.reason(of: error))
            return 2
        }
    }
}

/// The options of the smaller commands: names with a value, and names alone.
struct Options {
    var values: [String: String] = [:]
    var flags: Set<String> = []

    init(_ arguments: [String], of names: Set<String>, flags known: Set<String> = []) throws {
        var rest = arguments[...]
        while let argument = rest.popFirst() {
            if known.contains(argument) { flags.insert(argument); continue }
            guard names.contains(argument) else { throw Failure("\(argument) is no option of this command") }
            guard let value = rest.popFirst(), !value.isEmpty, !value.hasPrefix("--") else { throw Failure("\(argument) needs a value") }
            values[argument] = value
        }
    }
}
