import Foundation

/// Starts a command again in its own process. macOS sometimes takes a program that asks for a picture of a
/// window for the one before it, which has ended. It then refuses all that it asks for, or never answers. A
/// new start is asked about anew.
enum Again {
    private static let count = "EVENLY_AGAIN", kept = "EVENLY_INPUT"

    /// What the command read from its input, which cannot be read twice.
    static var input: Data? {
        get { getenv(kept).map { Data(String(cString: $0).utf8) } }
        set { if let newValue { setenv(kept, String(decoding: newValue, as: UTF8.self), 1) } else { unsetenv(kept) } }
    }

    /// Returns only when that was done often enough.
    static func start() async {
        let times = getenv(count).flatMap { Int(String(cString: $0)) } ?? 0
        guard times < 3, let program = Bundle.main.executablePath else { return }
        try? await Task.sleep(for: .milliseconds(200))
        setenv(count, "\(times + 1)", 1)
        execv(program, CommandLine.unsafeArgv)
    }

    /// What the work gives; nil when it takes longer than the limit. The work is left as it is then, as what
    /// waits for macOS cannot be ended.
    static func within<Result: Sendable>(_ limit: Duration, _ work: @escaping () async throws -> Result) async throws -> Result? {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Result?, any Error>) in
            var waiting: CheckedContinuation<Result?, any Error>? = continuation
            func answer(_ result: Swift.Result<Result?, any Error>) {
                waiting?.resume(with: result)
                waiting = nil
            }
            Task {
                do { answer(.success(try await work())) } catch { answer(.failure(error)) }
            }
            Task {
                try? await Task.sleep(for: limit)
                answer(.success(nil))
            }
        }
    }
}
