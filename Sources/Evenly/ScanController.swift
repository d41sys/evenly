import AppKit
import Carbon.HIToolbox
import EvenlyCore

/// Looks at the app in front and keeps the list and the marks on screen until Escape, or until
/// another app comes to the front.
final class ScanController {
    private var overlay: OverlayPanel?
    private var results: ResultsPanel?
    private var escape: GlobalHotKey?
    private var work: Task<Void, Never>?
    private var measured: pid_t?
    private var hasAskedForPermission = false
    /// The last scan of each app on each kind of screen, to tell what a fix did. Gone when Evenly quits.
    private var lastScans: [String: ScanFile] = [:]

    init() {
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let process = app?.processIdentifier, isRegular = app?.activationPolicy == .regular
            MainActor.assumeIsolated { self?.appCameToFront(process, isRegular: isRegular) }
        }
    }

    func scanFrontApp() {
        guard let app = NSWorkspace.shared.frontmostApplication else { return }
        scan(app)
    }

    func scan(_ app: NSRunningApplication) {
        close()
        Report.removeOldFiles()
        let process = app.processIdentifier
        measured = process
        let model = ScanModel(appName: app.localizedName ?? "App", appID: app.bundleIdentifier ?? app.localizedName ?? "\(process)")
        let window = WindowList.front(of: process).last?.frame
        guard let screen = screen(of: window) ?? NSScreen.main else { return }

        let results = ResultsPanel(model: model) { [weak self] in self?.close() }
        self.results = results
        results.contentView?.layoutSubtreeIfNeeded()
        results.place(beside: flipped(window ?? flipped(screen.frame)), on: screen)
        // The list is not in the pictures, which are of the app's own windows only.
        results.orderFrontRegardless()
        // Escape works while the looked-at app keeps the focus.
        escape = GlobalHotKey(key: kVK_Escape) { [weak self] in self?.close() }

        guard CGPreflightScreenCaptureAccess() else {
            model.state = .needsPermission
            // The list of apps in System Settings has this one only after it asked.
            if !hasAskedForPermission { CGRequestScreenCaptureAccess() }
            hasAskedForPermission = true
            return
        }
        // An app that was built again is another process with the same identifier.
        let name = app.bundleIdentifier ?? model.appName
        work = Task { await look(at: process, called: name, model, on: screen) }
    }

    /// The marks belong to one app, so they go when another one takes its place, also while it is
    /// still being measured. A dialog of the system is no such app. Without the permission there is
    /// no work, and what to do about that has to stay in sight.
    private func appCameToFront(_ process: pid_t?, isRegular: Bool) {
        guard isRegular, process != measured, work != nil else { return }
        close()
    }

    func close() {
        work?.cancel()
        work = nil
        overlay?.close()
        overlay = nil
        results?.close()
        results = nil
        escape = nil
    }

    private func look(at process: pid_t, called name: String, _ model: ScanModel, on screen: NSScreen) async {
        let shots: [WindowShot]
        do {
            shots = try await WindowCapture.shots(of: process)
        } catch {
            model.state = .failed(error.localizedDescription)
            return
        }
        guard !shots.isEmpty else {
            model.state = .failed("This app has no open window.")
            return
        }
        // A screen with fewer pixels shows less, so it is compared with itself.
        let name = "\(name) at \(shots[0].scale)"
        let earlier = lastScans[name].flatMap { $0.pictures.contains { !$0.findings.isEmpty } ? $0 : nil }
        var scan = await Scan(shots, ignoring: model.ignoring)
        // What is new comes first, and what is ignored is known by its words, so the list waits for them
        // rather than change under the pointer.
        let waits = TextReader.isReady && (earlier != nil || !model.ignoring.isEmpty)
        if waits { scan = await scan.withText(since: earlier) }
        guard !Task.isCancelled else { return }
        model.frames = Dictionary(uniqueKeysWithValues: shots.map { ($0.id, $0.frame) })
        model.state = .done(scan)
        let overlay = OverlayPanel(model: model, screen: screen, origin: flipped(screen.frame).origin)
        self.overlay = overlay
        overlay.orderFrontRegardless()

        async let following: Void = follow(process, shots, model)
        if !waits {
            let named = await scan.withText(since: earlier)
            guard !Task.isCancelled else { return }
            scan = named
            model.state = .done(scan)
        }
        if scan.hasWords { lastScans[name] = scan.file }
        await following
    }

    /// Keeps the marks on their windows. The marks of a window that closed or changed size go away,
    /// as what they are on has moved.
    private func follow(_ process: pid_t, _ shots: [WindowShot], _ model: ScanModel) async {
        while !Task.isCancelled {
            let now = WindowList.frames(of: process)
            let frames = Dictionary(uniqueKeysWithValues: shots.compactMap { shot in
                now[shot.id].flatMap { $0.size == shot.frame.size ? (shot.id, $0) : nil }
            })
            if frames != model.frames { model.frames = frames }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    private func screen(of window: CGRect?) -> NSScreen? {
        guard let window else { return nil }
        func shared(_ screen: NSScreen) -> Double {
            let part = flipped(screen.frame).intersection(window)
            return part.isNull ? 0 : part.width * part.height
        }
        return NSScreen.screens.max { shared($0) < shared($1) }
    }

    /// AppKit measures from the bottom left of the first screen, the window server from its top
    /// left. The same sum turns either into the other.
    private func flipped(_ rect: CGRect) -> CGRect {
        let height = NSScreen.screens.first?.frame.height ?? 0
        return CGRect(x: rect.minX, y: height - rect.maxY, width: rect.width, height: rect.height)
    }
}
