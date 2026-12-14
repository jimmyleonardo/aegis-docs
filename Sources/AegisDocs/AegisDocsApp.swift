import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        Task { @MainActor in
            GlobalHotKeyManager.shared.register()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        Task { @MainActor in
            GlobalHotKeyManager.shared.unregister()
        }
    }
}

@main
struct AegisDocsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var store = DocStore()

    var body: some Scene {
        WindowGroup("AegisDocs", id: "main") {
            MainWorkspaceView()
                .environment(store)
                .frame(minWidth: 960, minHeight: 620)
        }
        .defaultSize(width: 1280, height: 800)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About AegisDocs") {
                    NotificationCenter.default.post(name: .aegisDocsOpenHelp, object: nil)
                }
                Button("Check for Updates...") {
                    Task { await store.updater.checkForUpdates(silent: false) }
                }
            }

            CommandGroup(replacing: .help) {
                Button("AegisDocs Help & Guide") {
                    NotificationCenter.default.post(name: .aegisDocsOpenHelp, object: nil)
                }
                .keyboardShortcut("?", modifiers: .command)
            }

            CommandGroup(replacing: .newItem) {
                Button("New Markdown Note (.md)") {
                    NotificationCenter.default.post(name: .aegisDocsNewItem, object: nil)
                }
                .keyboardShortcut("n", modifiers: .command)

                Button("New Local .md File on Disk...") {
                    store.createLocalMarkdownFileViaPanel()
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])

                Button("New Web Tab") {
                    store.openURLInNewTab(title: "New Tab", urlString: "https://developer.apple.com/documentation")
                }
                .keyboardShortcut("t", modifiers: .command)

                Divider()

                Button("Export Library & Courses (JSON)...") {
                    store.exportLibraryJSON()
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])

                Button("Import Backup JSON...") {
                    store.importLibraryJSON()
                }
                .keyboardShortcut("i", modifiers: [.command, .shift])
            }

            CommandMenu("Navigate") {
                Button("Today's Daily Note") {
                    NotificationCenter.default.post(name: .aegisDocsOpenDailyNote, object: nil)
                }
                .keyboardShortcut("d", modifiers: .command)

                Button("Open Knowledge Graph") {
                    NotificationCenter.default.post(name: .aegisDocsOpenGraph, object: nil)
                }
                .keyboardShortcut("g", modifiers: .command)

                Button("Toggle Left Panel") {
                    NotificationCenter.default.post(name: .aegisDocsToggleSidebar, object: nil)
                }
                .keyboardShortcut("\\", modifiers: .command)

                Button("Toggle Right Inspector (Links & Clusters)") {
                    NotificationCenter.default.post(name: .aegisDocsToggleInspector, object: nil)
                }
                .keyboardShortcut("\\", modifiers: [.command, .option])

                Button("Quick Search...") {
                    NotificationCenter.default.post(name: .aegisDocsOpenQuickSearch, object: nil)
                }
                .keyboardShortcut("k", modifiers: .command)

                Button("Close Current Tab") {
                    if let activeID = store.activeTabID {
                        WebSessionRegistry.shared.removeSession(for: activeID)
                        store.closeTab(activeID)
                    }
                }
                .keyboardShortcut("w", modifiers: .command)

                Divider()

                Picker("Appearance", selection: Binding(
                    get: { store.themeMode },
                    set: { store.setThemeMode($0) }
                )) {
                    ForEach(AppThemeMode.allCases) { mode in
                        Label(mode.displayName, systemImage: mode.systemImage).tag(mode)
                    }
                }
            }
        }

        MenuBarExtra {
            MenuBarQuickLauncher()
                .environment(store)
        } label: {
            Image(nsImage: Self.statusBarTemplateIcon())
                .accessibilityLabel("AegisDocs")
        }
        .menuBarExtraStyle(.window)
    }

    /// Crisp 18x18 macOS template status-bar icon matching the modern AegisDocs Shield + Constellation glyph.
    private static func statusBarTemplateIcon() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let img = NSImage(size: size, flipped: false) { rect in
            NSColor.black.setStroke()
            NSColor.black.setFill()

            // Modern shield outline
            let shield = NSBezierPath()
            shield.move(to: NSPoint(x: 9, y: 16.5))
            shield.line(to: NSPoint(x: 15.2, y: 13.8))
            shield.line(to: NSPoint(x: 14.5, y: 7.4))
            shield.curve(to: NSPoint(x: 9, y: 1.6), controlPoint1: NSPoint(x: 14.1, y: 4.5), controlPoint2: NSPoint(x: 11.7, y: 2.6))
            shield.curve(to: NSPoint(x: 3.5, y: 7.4), controlPoint1: NSPoint(x: 6.3, y: 2.6), controlPoint2: NSPoint(x: 3.9, y: 4.5))
            shield.line(to: NSPoint(x: 2.8, y: 13.8))
            shield.close()
            shield.lineWidth = 1.5
            shield.lineJoinStyle = .round
            shield.stroke()

            // Inner 3-node knowledge constellation
            let p1 = NSPoint(x: 9, y: 11.8)
            let p2 = NSPoint(x: 6.2, y: 7.2)
            let p3 = NSPoint(x: 11.8, y: 7.2)

            let links = NSBezierPath()
            links.move(to: p1); links.line(to: p2)
            links.move(to: p1); links.line(to: p3)
            links.move(to: p2); links.line(to: p3)
            links.lineWidth = 1.1
            links.stroke()

            for pt in [p1, p2, p3] {
                NSBezierPath(ovalIn: NSRect(x: pt.x - 1.5, y: pt.y - 1.5, width: 3.0, height: 3.0)).fill()
            }
            return true
        }
        img.isTemplate = true
        return img
    }
}
