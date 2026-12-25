import AppKit
import Carbon.HIToolbox

final class AppDelegate: NSObject, NSApplicationDelegate {
    let controller = ScanController()
    private var hotKey: GlobalHotKey?

    func applicationDidFinishLaunching(_ notification: Notification) {
        hotKey = GlobalHotKey(key: kVK_ANSI_L, modifiers: controlKey | optionKey) { [controller] in
            controller.scanFrontApp()
        }
        Report.removeOldFiles()
        Task(priority: .background) { await TextReader.warmUp() }
        // `Evenly scan <pid>` looks at that app straight away.
        let arguments = CommandLine.arguments
        if arguments.count == 3, arguments[1] == "scan", let process = pid_t(arguments[2]),
            let app = NSRunningApplication(processIdentifier: process) {
            controller.scan(app)
        }
    }
}
