import AppKit

enum Relaunch {
    /// Starts a new copy of the app, then ends this one.
    static func now() {
        let settings = NSWorkspace.OpenConfiguration()
        settings.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: settings) { _, error in
            guard error == nil else { return }
            Task { @MainActor in NSApp.terminate(nil) }
        }
    }
}
