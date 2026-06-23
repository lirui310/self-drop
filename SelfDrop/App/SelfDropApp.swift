import AppKit
import SwiftUI

@main
struct SelfDropApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @ObservedObject private var store = TrayStore.shared
    @ObservedObject private var panelController = ShelfPanelController.shared

    var body: some Scene {
        MenuBarExtra {
            Button(panelController.presentationState.isExpanded ? "收起托盘" : "显示托盘") {
                panelController.toggle()
            }

            Button("新建托盘") {
                store.createTray()
                panelController.showExpanded()
            }

            Divider()

            SettingsLink {
                Label("设置…", systemImage: "gearshape")
            }

            Divider()

            Button("退出 SelfDrop") {
                NSApp.terminate(nil)
            }
            .keyboardShortcut("q")
        } label: {
            Label("SelfDrop", systemImage: "tray.2.fill")
        }

        Settings {
            SettingsView()
        }
    }
}

