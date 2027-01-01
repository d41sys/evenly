import AppKit
import EvenlyCore
import ScreenCaptureKit

/// Why a command cannot go on, in words for whoever runs it.
struct Failure: Error {
    let reason: String

    init(_ reason: String) { self.reason = reason }

    static func reason(of error: any Error) -> String { (error as? Failure)?.reason ?? error.localizedDescription }
}

/// An app that is open, for the commands to measure.
struct RunningApp {
    private let app: NSRunningApplication

    var name: String { app.localizedName ?? "The app" }
    /// What its ignored gaps are listed by.
    var id: String { app.bundleIdentifier ?? app.localizedName ?? "" }

    func isCalled(_ name: String) -> Bool { app.bundleIdentifier == name || app.localizedName?.caseInsensitiveCompare(name) == .orderedSame }

    /// Finds it by its name, its bundle identifier or its process id.
    init(named name: String) throws {
        guard !Self.hasOwnPermission else { throw Failure("Run this command from a terminal") }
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
        self.app = app
    }

    /// Finds it, also when it was only just opened: a program that was just built takes some seconds.
    static func opening(_ name: String, within limit: Duration) async throws -> RunningApp {
        let end = ContinuousClock.now + limit
        while true {
            do { return try RunningApp(named: name) } catch {
                guard ContinuousClock.now < end else { throw error }
                try await Task.sleep(for: .milliseconds(200))
            }
        }
    }

    /// The windows as they are once two scans in a row measure the same, as an app that was just opened
    /// may still move its boxes, or have no window yet. False when they went on for three seconds.
    func scan(ignoring: [Ignored], steps: [Double] = []) async throws -> (Scan, isStill: Bool) {
        guard CGPreflightScreenCaptureAccess() else {
            throw Failure("Screen recording is off for the app that runs this command. "
                + "Turn it on in System Settings, Privacy & Security, Screen & System Audio Recording, then reopen that app.")
        }
        let end = ContinuousClock.now + .seconds(3)
        var last = await scanOnce(ignoring, steps)
        repeat {
            try await Task.sleep(for: .milliseconds(150))
            let next = await scanOnce(ignoring, steps)
            if let before = try? last.get(), let now = try? next.get(), now.measures(sameAs: before) { return (now, true) }
            last = next
        } while ContinuousClock.now < end
        return (try last.get(), false)
    }

    /// A window may close while its picture is taken.
    private func scanOnce(_ ignoring: [Ignored], _ steps: [Double]) async -> Result<Scan, any Error> {
        do {
            let process = app.processIdentifier
            guard let shots = try await Again.within(.seconds(10), { try await WindowCapture.shots(of: process) }) else {
                await Again.start()
                throw Failure("macOS gave no picture of its window. Run this again")
            }
            guard !shots.isEmpty else { throw Failure("\(name) has no window on the screen") }
            return .success(await Scan(shots, ignoring: ignoring, steps: steps))
        } catch {
            // The permission is on, as that was looked at first.
            if (error as? SCStreamError)?.code == .userDeclined {
                await Again.start()
                return .failure(Failure("macOS refused a picture of its window, though it is allowed. Run this again"))
            }
            return .failure(error)
        }
    }

    /// The program that runs, when it was built and when it was opened. Nil when macOS does not say.
    var program: (path: String, built: Date, opened: Date)? {
        guard let path = app.executableURL?.resolvingSymlinksInPath() else { return nil }
        // A build that changes only a resource signs the app again and leaves the program as it was.
        let files = [path] + (app.bundleURL.map { [$0.appending(path: "Contents/_CodeSignature/CodeResources")] } ?? [])
        let built = files.compactMap { (try? FileManager.default.attributesOfItem(atPath: $0.path(percentEncoded: false)))?[.modificationDate] as? Date }.max()
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard let built, proc_pidinfo(app.processIdentifier, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        let opened = Date(timeIntervalSince1970: Double(info.pbi_start_tvsec) + Double(info.pbi_start_tvusec) / 1_000_000)
        return (path.path(percentEncoded: false), built, opened)
    }

    /// Whether macOS asks for Evenly's permission and not for that of the program that runs this, as
    /// when it was opened as an app. Whoever did so could read windows it may not see itself.
    private static var hasOwnPermission: Bool {
        typealias Responsible = @convention(c) (pid_t) -> pid_t
        // No header has it, and without it only the plain way of opening an app is seen.
        guard let found = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid")
        else { return getppid() == 1 }
        return unsafeBitCast(found, to: Responsible.self)(getpid()) == getpid()
    }
}

nonisolated func complain(_ text: String) {
    FileHandle.standardError.write(Data("\(text)\n".utf8))
}
