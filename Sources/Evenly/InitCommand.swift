import EvenlyCore
import Foundation

/// `evenly init`: makes Claude Code run `evenly hook` in a project each time an agent is about to stop, and
/// tells agents about it. What the files had stays.
struct InitCommand {
    static let usage = """
        Usage: evenly init --app <name or bundle identifier>
               Checks the gaps of the app each time an agent in this folder stops.
               evenly init --remove
        """

    let arguments: [String]
    var root = URL(filePath: FileManager.default.currentDirectoryPath)
    var program = Bundle.main.executablePath ?? CommandLine.arguments[0]

    func run() async -> Int32 {
        do {
            let options = try Options(arguments, of: ["--app"], flags: ["--remove"])
            if options.flags.contains("--remove") {
                try remove()
                print("Evenly no longer runs in \(root.path(percentEncoded: false)). \(FileManager.default.fileExists(atPath: Project.acceptedFile(in: root).path(percentEncoded: false)) ? "The accepted pages stay in .evenly/accepted.json." : "")")
                return 0
            }
            let known = FileManager.default.fileExists(atPath: Project.configFile(in: root).path(percentEncoded: false)) ? try Project(at: root) : nil
            guard let app = options.values["--app"] ?? known?.config.app else { throw Failure("Name the app with --app\n\n\(Self.usage)") }
            try add(app, to: known?.config)
        } catch {
            complain(Failure.reason(of: error))
            return 2
        }
        print("""
            Evenly checks the gaps each time an agent in this folder stops after a change of the interface.
            Added to .claude/settings.json, .evenly/config.json and \(guide.lastPathComponent). Start the agent again to load it.
            To take the pages as they are now, open each one and run: \(CommandLine.arguments[0].inShell) accept
            """)
        let note = Task {
            try await Task.sleep(for: .seconds(3))
            complain("Preparing the text reader. The first time after an install takes a few minutes.")
        }
        await TextReader.warmUp()
        note.cancel()
        return 0
    }

    private var settings: URL { root.appending(path: ".claude/settings.json") }

    /// Where agents read what to do in this folder.
    private var guide: URL {
        let agents = root.appending(path: "AGENTS.md"), claude = root.appending(path: "CLAUDE.md")
        func isThere(_ file: URL) -> Bool { FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) }
        return !isThere(agents) && isThere(claude) ? claude : agents
    }

    func add(_ app: String, to known: Project.Config? = nil) throws {
        // The one file that may be wrong comes first, so that nothing is written when it is.
        var json = try readSettings() ?? .object([])
        try addHook(to: &json)
        let text = try readGuide(guide)
        var config = known ?? Project.Config(app: app)
        config.app = app
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try write(String(decoding: encoder.encode(config), as: UTF8.self) + "\n", to: Project.configFile(in: root))
        try write(json.formatted() + "\n", to: settings)
        let rest = Self.withoutGuide(text)
        try write((rest.isEmpty ? "" : rest + "\n") + Self.guide(app), to: guide)
        // What is there now is not the work of an agent that stops next.
        var state = HookState()
        if let interface = try Project(at: root)?.interface() { (state.done, state.files) = (interface.sum, interface.files) }
        try state.save(for: root)
    }

    func remove() throws {
        if var json = try readSettings() {
            let before = json
            removeHook(from: &json)
            if json != before {
                if json == .object([]) { try FileManager.default.removeItem(at: settings) } else { try write(json.formatted() + "\n", to: settings) }
            }
        }
        for name in ["AGENTS.md", "CLAUDE.md"] {
            let file = root.appending(path: name)
            guard let text = try? String(contentsOf: file, encoding: .utf8), text.contains(Self.start) else { continue }
            let rest = Self.withoutGuide(text)
            if rest.isEmpty { try FileManager.default.removeItem(at: file) } else { try write(rest, to: file) }
        }
        try? FileManager.default.removeItem(at: Project.configFile(in: root))
        try? FileManager.default.removeItem(at: HookState.file(of: root))
        // Only when nothing else is in them.
        for folder in [Project.configFile(in: root), settings] { rmdir(folder.deletingLastPathComponent().path(percentEncoded: false)) }
    }

    private func readGuide(_ file: URL) throws -> String {
        guard FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) else { return "" }
        guard let text = try? String(contentsOf: file, encoding: .utf8) else {
            throw Failure("\(file.path(percentEncoded: false)) is not UTF-8 text, so nothing was changed")
        }
        return text
    }

    private func write(_ text: String, to file: URL) throws {
        guard (try? String(contentsOf: file, encoding: .utf8)) != text else { return }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Not atomic, as that would put a file in the place of a link.
        try Data(text.utf8).write(to: file)
    }

    // MARK: The settings of Claude Code

    private func readSettings() throws -> OrderedJSON? {
        guard let data = try? Data(contentsOf: settings) else { return nil }
        guard let json = OrderedJSON(data), case .object = json else {
            throw Failure("\(settings.path(percentEncoded: false)) is not plain JSON, so nothing was changed")
        }
        return json
    }

    /// Does nothing on a Mac that has no Evenly in this place, as the file may be shared.
    private var command: String {
        let home = NSHomeDirectory() + "/", isAtHome = program.hasPrefix(home)
        let path = (isAtHome ? String(program.dropFirst(home.count)) : program).replacing("'", with: "'\\''")
        return "E=\(isAtHome ? #""$HOME"/"# : "")'\(path)'; \(Self.call)"
    }

    private static let call = #"[ ! -x "$E" ] || "$E" hook"#

    private static func isOurs(_ hook: OrderedJSON) -> Bool {
        guard case .literal(let command) = hook["command"], case .literal(let ours) = OrderedJSON.text(call) else { return false }
        return command.hasSuffix(ours.dropFirst())
    }

    private func addHook(to json: inout OrderedJSON) throws {
        // The first use of a new copy of Evenly prepares its text reader, which takes minutes.
        let hook = OrderedJSON.object([
            .init(key: #""type""#, value: .text("command")), .init(key: #""command""#, value: .text(command)),
            .init(key: #""timeout""#, value: .literal("600")),
        ])
        var hooks = json["hooks"] ?? .object([])
        guard case .object = hooks, case .array(var groups) = hooks["Stop"] ?? .array([]) else {
            throw Failure("The hooks in \(settings.path(percentEncoded: false)) are not as Claude Code writes them, so nothing was changed")
        }
        var isThere = false
        for index in groups.indices {
            guard case .array(let list) = groups[index]["hooks"], list.contains(where: Self.isOurs) else { continue }
            groups[index]["hooks"] = .array(list.map { Self.isOurs($0) ? hook : $0 })
            isThere = true
        }
        if !isThere { groups.append(.object([.init(key: #""hooks""#, value: .array([hook]))])) }
        hooks["Stop"] = .array(groups)
        json["hooks"] = hooks
    }

    private func removeHook(from json: inout OrderedJSON) {
        guard var hooks = json["hooks"], case .array(let groups) = hooks["Stop"] else { return }
        let left = groups.compactMap { group -> OrderedJSON? in
            guard case .array(let list) = group["hooks"], list.contains(where: Self.isOurs) else { return group }
            let others = list.filter { !Self.isOurs($0) }
            var group = group
            group["hooks"] = .array(others)
            return others.isEmpty ? nil : group
        }
        guard left != groups else { return }
        hooks["Stop"] = left.isEmpty ? nil : .array(left)
        json["hooks"] = hooks == .object([]) ? nil : hooks
    }

    // MARK: The words for agents

    private static let start = "<!-- evenly: written by Evenly init -->", end = "<!-- /evenly -->"

    private static func guide(_ app: String) -> String {
        """
        \(start)
        ## Gaps in the interface

        Evenly measures the window of \(app) when you stop after a change of the interface, and tells you which gaps are uneven. So before you stop:

        - Build the app, close the old one and open the new one. An old build is not measured.
        - Leave it open on the page you changed. Only the page in sight is measured.
        - Fix the component, not each place where it is used.

        Only the person decides that a gap is meant. Do not run `evenly accept`, and do not change `.evenly` or the list of ignored gaps.
        \(end)

        """
    }

    private static func withoutGuide(_ text: String) -> String {
        guard let from = text.range(of: start), let to = text.range(of: end, range: from.upperBound..<text.endIndex) else { return text }
        let before = text[..<from.lowerBound], after = text[to.upperBound...].drop { $0 == "\n" }
        // The empty line before it was added with it.
        return String(after.isEmpty ? (before.hasSuffix("\n\n") ? before.dropLast() : before) : before + after)
    }
}
