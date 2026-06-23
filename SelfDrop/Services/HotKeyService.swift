import Carbon
import Foundation

final class HotKeyService: @unchecked Sendable {
    static let shared = HotKeyService()

    private var hotKey: EventHotKeyRef?
    private var eventHandler: EventHandlerRef?
    private var action: (@MainActor () -> Void)?

    private init() {}

    deinit {
        unregister()
    }

    func register(action: @escaping @MainActor () -> Void) {
        unregister()
        self.action = action

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let installStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, userData in
                guard let userData else { return OSStatus(eventNotHandledErr) }
                let service = Unmanaged<HotKeyService>.fromOpaque(userData).takeUnretainedValue()
                Task { @MainActor in service.action?() }
                return noErr
            },
            1,
            &eventType,
            Unmanaged.passUnretained(self).toOpaque(),
            &eventHandler
        )
        if installStatus != noErr {
            NSLog("SelfDrop: 无法安装全局热键事件处理器 (status: \(installStatus))")
            return
        }

        let identifier = EventHotKeyID(signature: 0x53445250, id: 1) // SDRP
        let registerStatus = RegisterEventHotKey(
            UInt32(kVK_Space),
            UInt32(cmdKey | shiftKey),
            identifier,
            GetApplicationEventTarget(),
            0,
            &hotKey
        )
        if registerStatus != noErr {
            NSLog("SelfDrop: 无法注册全局热键 ⌘⇧Space (status: \(registerStatus))，可能已被其他应用占用。")
        }
    }

    func unregister() {
        if let hotKey {
            UnregisterEventHotKey(hotKey)
            self.hotKey = nil
        }
        if let eventHandler {
            RemoveEventHandler(eventHandler)
            self.eventHandler = nil
        }
    }
}

