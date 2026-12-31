import CoreGraphics
import EvenlyCore
import ScreenCaptureKit

enum WindowCapture {
    /// Pictures of the front window of an app and of what is open over it, front first.
    static func shots(of process: pid_t) async throws -> [WindowShot] {
        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        var shots: [WindowShot] = []
        for entry in WindowList.front(of: process) {
            guard let window = content.windows.first(where: { $0.windowID == entry.id }) else { continue }
            let filter = SCContentFilter(desktopIndependentWindow: window)
            let scale = Double(filter.pointPixelScale)
            let settings = SCStreamConfiguration()
            settings.width = Int(entry.frame.width * scale)
            settings.height = Int(entry.frame.height * scale)
            settings.showsCursor = false
            settings.ignoreShadowsSingleWindow = true
            // A popup is a window of its own here. Taken along, it would shrink the picture to fit.
            settings.includeChildWindows = false
            settings.captureResolution = .best
            settings.colorSpaceName = CGColorSpace.sRGB
            let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: settings)
            shots.append(WindowShot(id: entry.id, title: (window.title ?? "").asLabel, frame: entry.frame, image: image, scale: scale))
        }
        return shots
    }
}
