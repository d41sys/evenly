import CoreGraphics
import Foundation

/// The windows on screen, as the window server lists them. Reading this needs no permission.
enum WindowList {
    struct Entry {
        let id: CGWindowID
        let frame: CGRect
        let layer: Int

        /// Whether this is a small window on top of a much larger one of the same app.
        func isPopup(over other: Entry) -> Bool {
            other.layer == 0 && frame.intersects(other.frame)
                && frame.width * frame.height < other.frame.width * other.frame.height / 2
        }
    }

    /// The front window of an app and whatever it has open over it (popups, menus, sheets), front first.
    static func front(of process: pid_t) -> [Entry] { front(of: entries(of: process)) }

    static func front(of entries: [Entry]) -> [Entry] {
        let windows = entries.filter { $0.frame.width >= 40 && $0.frame.height >= 24 }
        guard let main = windows.indices.first(where: { index in
            windows[index].layer == 0 && !windows[(index + 1)...].contains { windows[index].isPopup(over: $0) }
        }) else { return windows }
        return Array(windows[...main])
    }

    static func frames(of process: pid_t) -> [CGWindowID: CGRect] {
        Dictionary(entries(of: process).map { ($0.id, $0.frame) }, uniquingKeysWith: { first, _ in first })
    }

    private static func entries(of process: pid_t) -> [Entry] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        return (list as? [[CFString: Any]] ?? []).compactMap { window in
            guard window[kCGWindowOwnerPID] as? pid_t == process,
                let id = window[kCGWindowNumber] as? CGWindowID,
                (window[kCGWindowAlpha] as? Double ?? 1) > 0.05,
                let bounds = window[kCGWindowBounds] as? NSDictionary,
                let frame = CGRect(dictionaryRepresentation: bounds)
            else { return nil }
            return Entry(id: id, frame: frame, layer: window[kCGWindowLayer] as? Int ?? 0)
        }
    }
}
