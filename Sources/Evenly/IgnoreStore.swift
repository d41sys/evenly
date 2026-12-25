import EvenlyCore
import Foundation

/// The ignored faults, on disk. Read again for each scan, as the file may be shared and edited.
struct IgnoreStore {
    static let file = URL.applicationSupportDirectory.appending(path: "Evenly/ignored.json")

    private(set) var content = IgnoreFile()
    /// False when the file is there and cannot be read. Nothing is ignored then, and nothing is
    /// written over it.
    private(set) var isReadable = true

    init() {
        guard FileManager.default.fileExists(atPath: Self.file.path(percentEncoded: false)) else { return }
        if let data = try? Data(contentsOf: Self.file), let content = IgnoreFile(data) {
            self.content = content
        } else {
            isReadable = false
        }
    }

    /// Changes what is ignored and writes it down. False when it could not be written.
    mutating func change(_ change: (inout IgnoreFile) -> Void) -> Bool {
        guard isReadable else { return false }
        var new = content
        change(&new)
        do {
            try FileManager.default.createDirectory(at: Self.file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try new.encoded().write(to: Self.file, options: .atomic)
        } catch {
            return false
        }
        content = new
        return true
    }
}
