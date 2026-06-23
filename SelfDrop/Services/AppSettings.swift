import Combine
import Foundation
import ServiceManagement

@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private enum Key {
        static let collapseDelay = "collapseDelay"
        static let followsMouseScreen = "followsMouseScreen"
    }

    @Published var collapseDelay: Double {
        didSet { UserDefaults.standard.set(collapseDelay, forKey: Key.collapseDelay) }
    }

    @Published var followsMouseScreen: Bool {
        didSet { UserDefaults.standard.set(followsMouseScreen, forKey: Key.followsMouseScreen) }
    }

    @Published private(set) var launchAtLoginEnabled: Bool
    @Published private(set) var launchAtLoginError: String?

    private init() {
        let storedDelay = UserDefaults.standard.object(forKey: Key.collapseDelay) as? Double
        collapseDelay = storedDelay ?? 0.65
        if UserDefaults.standard.object(forKey: Key.followsMouseScreen) == nil {
            followsMouseScreen = true
        } else {
            followsMouseScreen = UserDefaults.standard.bool(forKey: Key.followsMouseScreen)
        }
        launchAtLoginEnabled = SMAppService.mainApp.status == .enabled
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLoginEnabled = SMAppService.mainApp.status == .enabled
            launchAtLoginError = nil
        } catch {
            launchAtLoginEnabled = SMAppService.mainApp.status == .enabled
            launchAtLoginError = error.localizedDescription
        }
    }
}
