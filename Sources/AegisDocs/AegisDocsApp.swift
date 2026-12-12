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

        MenuBarExtra("AegisDocs", systemImage: "books.vertical.fill") {
            MenuBarQuickLauncher()
                .environment(store)
        }
        .menuBarExtraStyle(.window)
    }
}
