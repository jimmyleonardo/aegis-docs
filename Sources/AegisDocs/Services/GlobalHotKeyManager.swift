import AppKit
import Carbon
import Foundation

extension Notification.Name {
    static let aegisDocsOpenQuickSearch = Notification.Name("AegisDocsOpenQuickSearch")
    static let aegisDocsNewItem = Notification.Name("AegisDocsNewItem")
    static let aegisDocsToggleSidebar = Notification.Name("AegisDocsToggleSidebar")
    static let aegisDocsToggleInspector = Notification.Name("AegisDocsToggleInspector")
    static let aegisDocsOpenGraph = Notification.Name("AegisDocsOpenGraph")
    static let aegisDocsOpenDailyNote = Notification.Name("AegisDocsOpenDailyNote")
    static let aegisDocsOpenHelp = Notification.Name("AegisDocsOpenHelp")
}

@MainActor
final class GlobalHotKeyManager {
    static let shared = GlobalHotKeyManager()

    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?

    private init() {}

    /// Registers Cmd+Shift+D globally to bring AegisDocs to front and focus Search.
    func register() {
        guard hotKeyRef == nil else { return }

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let callback: EventHandlerUPP = { _, _, _ -> OSStatus in
            DispatchQueue.main.async {
                NSApp.activate(ignoringOtherApps: true)
                if let window = NSApp.windows.first(where: { $0.canBecomeKey && $0.isVisible }) ?? NSApp.windows.first(where: { $0.canBecomeKey }) {
                    window.makeKeyAndOrderFront(nil)
                }
                NotificationCenter.default.post(name: .aegisDocsOpenQuickSearch, object: nil)
            }
            return noErr
        }

        InstallEventHandler(
            GetApplicationEventTarget(),
            callback,
            1,
            &eventType,
            nil,
            &eventHandlerRef
        )

        // 'D' key = kVK_ANSI_D (2), modifiers = cmdKey + shiftKey
        let hotKeyID = EventHotKeyID(signature: OSType(0x4147_4453), id: 1) // "AGDS"
        RegisterEventHotKey(
            UInt32(kVK_ANSI_D),
            UInt32(cmdKey | shiftKey),
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
    }

    func unregister() {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
            eventHandlerRef = nil
        }
    }
}
