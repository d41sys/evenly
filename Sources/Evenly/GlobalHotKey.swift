import AppKit
import Carbon.HIToolbox
import os

/// Calls `action` when the shortcut is pressed anywhere in macOS, for as long as this is kept.
final class GlobalHotKey {
    private static var lastID: UInt32 = 0
    private static let log = Logger(subsystem: "dev.d41sy.evenly", category: "shortcut")

    private var key: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let id: UInt32
    private let action: () -> Void

    init(key code: Int, modifiers: Int = 0, action: @escaping () -> Void) {
        Self.lastID += 1
        id = Self.lastID
        self.action = action
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, data in
            guard let data, let event else { return OSStatus(eventNotHandledErr) }
            var pressed = EventHotKeyID()
            GetEventParameter(
                event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                MemoryLayout<EventHotKeyID>.size, nil, &pressed)
            let number = pressed.id
            return MainActor.assumeIsolated {
                let hotKey = Unmanaged<GlobalHotKey>.fromOpaque(data).takeUnretainedValue()
                // Every handler hears every shortcut of the app.
                guard hotKey.id == number else { return OSStatus(eventNotHandledErr) }
                GlobalHotKey.log.notice("pressed \(number)")
                hotKey.action()
                return noErr
            }
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
        let status = RegisterEventHotKey(
            UInt32(code), UInt32(modifiers), EventHotKeyID(signature: 0x4556_454E, id: id),
            GetApplicationEventTarget(), 0, &key)
        GlobalHotKey.log.notice("registered \(self.id): \(status)")
    }

    isolated deinit {
        if let key { UnregisterEventHotKey(key) }
        if let handler { RemoveEventHandler(handler) }
    }
}
