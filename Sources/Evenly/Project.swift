import CryptoKit
import EvenlyCore
import Foundation

/// A folder with `.evenly/config.json` in it: the code of an app that Evenly checks when an agent stops.
struct Project {
    struct Config: Codable, Equatable {
        /// The app to measure, by its name or its bundle identifier.
        var app: String
        /// False for an app that shows a change without a build, as one with hot reload does.
        var build: Bool?
        /// Which files draw the interface, such as "Sources/App/*.swift". A star stands for any path.
        var files: [String]?
        /// The gaps that the design uses, in points. An even gap that is none of them is a suspect.
        var steps: [Double]?
    }

    let root: URL
    let config: Config

    static func configFile(in root: URL) -> URL { root.appending(path: ".evenly/config.json") }
    static func acceptedFile(in root: URL) -> URL { root.appending(path: ".evenly/accepted.json") }

    /// The nearest project at or above a folder; nil when there is none.
    init?(at folder: URL) throws {
        var root = Self.real(folder)
        while !FileManager.default.fileExists(atPath: Self.configFile(in: root).path(percentEncoded: false)) {
            guard root.pathComponents.count > 1 else { return nil }
            root = root.deletingLastPathComponent()
        }
        self.root = root
        guard let data = try? Data(contentsOf: Self.configFile(in: root)), let config = try? JSONDecoder().decode(Config.self, from: data)
        else { throw Failure("Evenly cannot read \(Self.configFile(in: root).path(percentEncoded: false))") }
        guard config.steps?.allSatisfy({ (0.5...100).contains($0) }) ?? true else {
            throw Failure("The steps in \(Self.configFile(in: root).path(percentEncoded: false)) have to be gaps in points, from 0.5 to 100")
        }
        self.config = config
    }

    /// The folder without links on the way, so that one project has one name.
    static func real(_ folder: URL) -> URL {
        guard let path = realpath(folder.path(percentEncoded: false), nil) else { return folder.standardizedFileURL }
        defer { free(path) }
        return URL(filePath: String(cString: path), directoryHint: .isDirectory)
    }

    /// Nil when nothing was accepted yet.
    func accepted() throws -> AcceptedFile? {
        let file = Self.acceptedFile(in: root)
        guard let data = try? Data(contentsOf: file) else { return nil }
        guard let accepted = AcceptedFile(data) else { throw Failure("Evenly cannot read \(file.path(percentEncoded: false))") }
        return accepted
    }

    private static let usual = ["swift", "m", "mm", "xib", "storyboard", "css", "scss", "less", "html", "vue", "svelte", "jsx", "tsx", "qml", "dart", "rs", "slint"]
        .map { "*.\($0)" }

    /// The files that draw the interface as they are now: which was changed last, and a sum that is
    /// another one after any change.
    /// Of the files that were there before and are gone, the folder tells when, the first time. Later it
    /// may have changed for another reason.
    func interface(before: [String] = [], gone known: [String: Date] = [:])
        -> (newest: (path: String, date: Date)?, sum: String, files: [String], gone: [String: Date]) {
        let patterns = config.files ?? Self.usual
        var hash = SHA256(), newest: (path: String, date: Date)?, files: [String] = [], gone: [String: Date] = [:]
        func date(of path: String) -> Date? {
            (try? FileManager.default.attributesOfItem(atPath: root.appending(path: path).path(percentEncoded: false)))?[.modificationDate] as? Date
        }
        for path in Self.files(in: root).sorted() {
            guard patterns.contains(where: { fnmatch($0, path, 0) == 0 }), config.files != nil || !Self.isTest(path),
                let facts = try? FileManager.default.attributesOfItem(atPath: root.appending(path: path).path(percentEncoded: false)),
                let date = facts[.modificationDate] as? Date else { continue }
            hash.update(data: Data("\(path)\0\(date.timeIntervalSince1970)\0\(facts[.size] ?? 0)\n".utf8))
            files.append(path)
            if date > newest?.date ?? .distantPast { newest = (path, date) }
        }
        for path in Set(before).subtracting(files) {
            var folder = (path as NSString).deletingLastPathComponent
            while !folder.isEmpty, date(of: folder) == nil { folder = (folder as NSString).deletingLastPathComponent }
            guard let date = known[path] ?? date(of: folder) else { continue }
            gone[path] = date
            if date > newest?.date ?? .distantPast { newest = (path, date) }
        }
        return (newest, hash.finalize().map { String(format: "%02x", $0) }.joined(), files, gone)
    }

    /// No build puts these into the app, so a change of one asks for none.
    private static func isTest(_ path: String) -> Bool {
        let parts = path.split(separator: "/").map(String.init), name = parts.last ?? ""
        return name == "Package.swift" || name.contains(".test.") || name.contains(".spec.")
            || parts.contains { part in
                let part = part.split(separator: ".").first.map(String.init) ?? ""
                return ["test", "tests", "__tests__", "spec", "specs"].contains(part.lowercased()) || part.hasSuffix("Tests")
            }
    }

    /// The paths in a folder without what git leaves out, or without the usual folders of a build.
    private static func files(in root: URL) -> [String] {
        let git = Process(), output = Pipe()
        git.executableURL = URL(filePath: "/usr/bin/git")
        git.arguments = ["-C", root.path(percentEncoded: false), "ls-files", "-z", "--cached", "--others", "--exclude-standard"]
        git.standardOutput = output
        git.standardError = FileHandle.nullDevice
        if (try? git.run()) != nil {
            let data = (try? output.fileHandleForReading.readToEnd()) ?? Data()
            git.waitUntilExit()
            if git.terminationStatus == 0 { return data.split(separator: 0).map { String(decoding: $0, as: UTF8.self) } }
        }
        let built: Set = ["node_modules", "build", "target", "DerivedData", "Pods", "dist"]
        let folder = FileManager.default.enumerator(atPath: root.path(percentEncoded: false))
        var paths: [String] = []
        while let path = folder?.nextObject() as? String {
            let name = path.split(separator: "/").last.map(String.init) ?? ""
            if name.hasPrefix(".") || built.contains(name) { folder?.skipDescendants(); continue }
            paths.append(path)
        }
        return paths
    }
}

/// What the hook knows from the last time it ran for a project. It is kept outside the project, as it is
/// of this Mac only.
struct HookState: Codable {
    /// The sum of the interface when it was last right, or given up.
    var done: String?
    /// The files it had then.
    var files: [String]?
    /// When those of them went that are gone.
    var gone: [String: Date]?
    /// The session and the sum when the person was last told that it could not be measured.
    var told: String?
    /// How many times in a row the agent of each session was kept from stopping.
    var blocks: [String: Int] = [:]

    static func file(of root: URL) -> URL {
        let name = SHA256.hash(data: Data(Project.real(root).path(percentEncoded: false).utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
        return IgnoreStore.file.deletingLastPathComponent().appending(path: "hook/\(name).json")
    }

    init(of root: URL) {
        self = (try? JSONDecoder().decode(HookState.self, from: Data(contentsOf: Self.file(of: root)))) ?? HookState()
    }

    init() {}

    func save(for root: URL) throws {
        let file = Self.file(of: root)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(self).write(to: file, options: .atomic)
    }
}
