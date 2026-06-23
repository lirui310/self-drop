import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        TrayStore.shared.startMonitoringAvailability()
        ShelfPanelController.shared.showCollapsed()
        ShelfPanelController.shared.startFollowingMouseScreen()
        HotKeyService.shared.register {
            ShelfPanelController.shared.toggle()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        HotKeyService.shared.unregister()
        ShelfPanelController.shared.stopFollowingMouseScreen()
        TrayStore.shared.stopMonitoringAvailability()
        TrayStore.shared.saveNow()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
