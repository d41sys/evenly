import SwiftUI

struct EvenlyApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        MenuBarExtra("Evenly", systemImage: "square.dashed.inset.filled") {
            Button("Measure Front Window") { delegate.controller.scanFrontApp() }
                .keyboardShortcut("l", modifiers: [.control, .option])
            Divider()
            Button("Quit Evenly") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
    }
}
