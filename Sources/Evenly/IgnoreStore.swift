import EvenlyCore
import Foundation

/// The ignored faults, on disk. Read again for each scan and each change, as the file may be shared and
/// edited.
struct IgnoreStore {
    enum Problem { case unreadable, unwritable }

    static let file = URL.applicationSupportDirectory.appending(path: "Evenly/ignored.json")

    private(set) var content = IgnoreFile()
    /// Unreadable: the file is there and makes no sense to this version. Nothing is ignored then, and
    /// nothing is written over it.
    private(set) var problem: Problem?

    init() {
        guard FileManager.default.fileExists(atPath: Self.file.path(percentEncoded: false)) else { return }
        if let data = try? Data(contentsOf: Self.file), let content = IgnoreFile(data) {
            self.content = content
        } else {
            problem = .unreadable
        }
    }

    /// Changes what is ignored and writes it down.
    mutating func change(_ change: (inout IgnoreFile) -> Void) {
        self = IgnoreStore()
        guard problem == nil else { return }
        var new = content
        change(&new)
        do {
            try FileManager.default.createDirectory(at: Self.file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try new.encoded().write(to: Self.file, options: .atomic)
            content = new
        } catch {
            problem = .unwritable
        }
    }
}
