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
    /// Keeps the marks on their windows.
    private var following: Task<Void, Never>?
    private var pointer: Any?
    /// Where the pointer was when the list opened. Until it moves, it points at nothing.
    private var rest: NSPoint?
    private var measured: NSRunningApplication?
    private var model: ScanModel?
    private var hasAskedForPermission = false
    /// The last scan of each app on each kind of screen, to tell what a fix did. Gone when Evenly quits.
    private var lastScans: [String: ScanFile] = [:]

    init() {
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated { self?.appCameToFront(app) }
        }
    }

    func scanFrontApp() {
        guard let app = NSWorkspace.shared.frontmostApplication else { return }
        // The shortcut once more, with the list still open, is its button.
        if app == measured, let model, model.canMeasureAgain { measureAgain(model) } else { scan(app) }
    }

    func scan(_ app: NSRunningApplication) {
        close()
        Report.removeOldFiles()
        let process = app.processIdentifier
        measured = app
        let model = ScanModel(appName: app.localizedName ?? "App", appID: app.bundleIdentifier ?? app.localizedName ?? "\(process)")
        self.model = model
        let window = WindowList.front(of: process).last?.frame
        guard let screen = screen(of: window) ?? NSScreen.main else { return }

        let results = ResultsPanel(model: model) { [weak self] in self?.measureAgain(model) } onClose: { [weak self] in self?.close() }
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
        work = Task { await look(at: app, model) }
        rest = NSEvent.mouseLocation
        // Hearing the pointer anywhere needs no permission, as hearing the keys would.
        pointer = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] _ in
            self?.point(model)
        }
    }

    /// Measures the same app once more, with the list staying where it is.
    private func measureAgain(_ model: ScanModel) {
        guard let measured, model.canMeasureAgain else { return }
        work?.cancel()
        model.isMeasuring = true
        work = Task { await look(at: measured, model) }
    }

    /// The marks belong to one app, so they go when another one takes its place, also while it is
    /// still being measured. A dialog of the system is no such app. Without the permission there is
    /// no work, and what to do about that has to stay in sight.
    private func appCameToFront(_ app: NSRunningApplication?) {
        guard let app, app.activationPolicy == .regular, app != measured, work != nil else { return }
        close()
    }

    private func point(_ model: ScanModel) {
        let pointer = NSEvent.mouseLocation
        if pointer != rest || isAsking { rest = nil }
        let isElsewhere = rest != nil || results?.frame.contains(pointer) == true
        model.point(at: isElsewhere ? nil : flipped(CGRect(origin: pointer, size: .zero)).origin, isAsking: isAsking)
    }

    /// Whether Option is down and no other key like it, as in the shortcut that opened the list.
    private var isAsking: Bool {
        NSEvent.modifierFlags.intersection([.option, .command, .control, .shift]) == .option
    }

    func close() {
        work?.cancel()
        work = nil
        following?.cancel()
        following = nil
        overlay?.close()
        overlay = nil
        results?.close()
        results = nil
        escape = nil
        if let pointer { NSEvent.removeMonitor(pointer) }
        pointer = nil
        model = nil
    }

    private func look(at app: NSRunningApplication, _ model: ScanModel) async {
        let process = app.processIdentifier
        defer { if !Task.isCancelled { (model.isMeasuring, model.isReading) = (false, false) } }
        let shots: [WindowShot]
        do {
            shots = try await WindowCapture.shots(of: process)
        } catch {
            guard !Task.isCancelled else { return }
            model.state = .failed(error.localizedDescription)
            return
        }
        guard !Task.isCancelled else { return }
        guard !shots.isEmpty else {
            model.state = .failed("This app has no open window.")
            return
        }
        // A screen with fewer pixels shows less, so it is compared with itself.
        let name = "\(app.bundleIdentifier ?? model.appName) at \(shots[0].scale)"
        let earlier = lastScans[name].flatMap { $0.pictures.contains { !$0.findings.isEmpty } ? $0 : nil }
        var scan = await Scan(shots, ignoring: model.ignoring)
        // What is new comes first, and what is ignored is known by its words, so the list waits for them
        // rather than change under the pointer.
        let waits = TextReader.isReady && (earlier != nil || !model.ignoring.isEmpty)
        if waits { scan = await scan.withText(since: earlier) }
        guard !Task.isCancelled else { return }
        model.frames = Dictionary(uniqueKeysWithValues: shots.map { ($0.id, $0.frame) })
        // One may have been ignored while this was measured.
        scan = scan.ignoring(model.ignoring)
        model.state = .done(scan)
        model.isMeasuring = false
        model.isReading = !waits
        show(model, on: screen(of: shots.last?.frame) ?? NSScreen.main)
        following?.cancel()
        following = Task { await follow(process, shots, model) }
        if !waits {
            let named = await scan.withText(since: earlier)
            guard !Task.isCancelled else { return }
            scan = named
            model.state = .done(scan)
        }
        if scan.hasWords { lastScans[name] = scan.file }
    }

    /// Puts the marks on a screen. The window may be on another one than the last time.
    private func show(_ model: ScanModel, on screen: NSScreen?) {
        guard let screen, overlay?.frame != screen.frame else { return }
        overlay?.close()
        let overlay = OverlayPanel(model: model, screen: screen, origin: flipped(screen.frame).origin)
        self.overlay = overlay
        overlay.orderFrontRegardless()
    }

    /// Keeps the marks on their windows, and knows what is under the pointer. The marks of a window that closed or changed size go away,
    /// as what they are on has moved.
    private func follow(_ process: pid_t, _ shots: [WindowShot], _ model: ScanModel) async {
        while !Task.isCancelled {
            let now = WindowList.frames(of: process)
            let frames = Dictionary(uniqueKeysWithValues: shots.compactMap { shot in
                now[shot.id].flatMap { $0.size == shot.frame.size ? (shot.id, $0) : nil }
            })
            if frames != model.frames { model.frames = frames }
            // The key may go down, or a popup away, while the pointer rests.
            point(model)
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
