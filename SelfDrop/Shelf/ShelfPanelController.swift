import AppKit
import Combine
import SwiftUI

@MainActor
final class ShelfPanelController: ObservableObject {
    static let shared = ShelfPanelController(store: .shared, settings: .shared)

    @Published private(set) var presentationState: ShelfPresentationState = .collapsed
    @Published private(set) var isVisible = false
    @Published private(set) var usesNotchSensor = false

    let store: TrayStore
    let settings: AppSettings

    private let panel = ShelfPanel()
    private var collapseWorkItem: DispatchWorkItem?
    private var hoverExpandWorkItem: DispatchWorkItem?
    private var hoverRevealGraceUntil: Date?
    private var screenFollowingTask: Task<Void, Never>?
    private var positionedScreenNumber: NSNumber?
    private var cancellables: Set<AnyCancellable> = []

    private let collapsedSize = NSSize(width: 152, height: 7)
    private let expandedSize = NSSize(width: 620, height: 292)

    init(store: TrayStore, settings: AppSettings) {
        self.store = store
        self.settings = settings

        let rootView = ShelfRootView(store: store, panelController: self)
        let hostingView = ShelfHostingView(rootView: rootView, store: store, panelController: self)
        panel.contentView = hostingView

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenParametersDidChange(_:)),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        settings.$followsMouseScreen
            .dropFirst()
            .sink { [weak self] _ in self?.reposition(animated: true) }
            .store(in: &cancellables)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    func showCollapsed() {
        cancelScheduledCollapse()
        presentationState = .collapsed
        panel.setFrame(frame(for: .collapsed), display: true)
        panel.orderFrontRegardless()
        isVisible = true
    }

    func startFollowingMouseScreen() {
        guard screenFollowingTask == nil else { return }
        screenFollowingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(120))
                guard !Task.isCancelled else { break }
                self?.followMouseScreenIfNeeded()
            }
        }
    }

    func stopFollowingMouseScreen() {
        screenFollowingTask?.cancel()
        screenFollowingTask = nil
    }

    func showExpanded() {
        expand(reason: .expanded)
    }

    func hide() {
        cancelScheduledCollapse()
        panel.orderOut(nil)
        isVisible = false
    }

    func toggle() {
        if !isVisible {
            showExpanded()
        } else if presentationState.isExpanded {
            collapse()
        } else {
            showExpanded()
        }
    }

    func beginDragHover() {
        cancelHoverExpansion()
        expand(reason: .dragHover)
    }

    func endDragHover() {
        scheduleCollapse()
    }

    func finishDrop() {
        presentationState = .expanded
        cancelScheduledCollapse()
    }

    func beginDraggingOut() {
        cancelScheduledCollapse()
        presentationState = .draggingOut
    }

    func finishDraggingOut() {
        presentationState = .expanded
        scheduleCollapse()
    }

    func pointerEntered() {
        hoverRevealGraceUntil = nil
        cancelScheduledCollapse()
    }

    func pointerExited() {
        guard presentationState != .draggingOut else { return }
        scheduleCollapse()
    }

    func collapsedHoverChanged(_ isInside: Bool) {
        guard presentationState == .collapsed else { return }
        cancelHoverExpansion()
        guard isInside else { return }

        let workItem = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                guard let self, self.presentationState == .collapsed else { return }
                self.hoverRevealGraceUntil = Date().addingTimeInterval(1.1)
                self.store.removeUnavailableItems()
                self.expand(reason: .expanded)
            }
        }
        hoverExpandWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: workItem)
    }

    func scheduleCollapse() {
        cancelScheduledCollapse()
        guard presentationState != .collapsed, presentationState != .draggingOut else { return }
        let workItem = DispatchWorkItem { [weak self] in
            Task { @MainActor in self?.collapse() }
        }
        collapseWorkItem = workItem
        let graceRemaining = max(0, hoverRevealGraceUntil?.timeIntervalSinceNow ?? 0)
        let delay = max(settings.collapseDelay, graceRemaining)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
    }

    func cancelScheduledCollapse() {
        collapseWorkItem?.cancel()
        collapseWorkItem = nil
    }

    func collapse() {
        guard presentationState != .draggingOut else { return }
        cancelScheduledCollapse()
        cancelHoverExpansion()
        hoverRevealGraceUntil = nil
        presentationState = .collapsed
        animatePanel(to: frame(for: .collapsed))
    }

    func reposition(animated: Bool) {
        let target = frame(for: presentationState)
        if animated {
            animatePanel(to: target)
        } else {
            panel.setFrame(target, display: true)
        }
    }

    private func expand(reason: ShelfPresentationState) {
        store.removeUnavailableItems()
        cancelScheduledCollapse()
        presentationState = reason
        if !isVisible {
            panel.setFrame(frame(for: reason), display: true)
            panel.orderFrontRegardless()
            isVisible = true
        } else {
            animatePanel(to: frame(for: reason))
        }
    }

    private func frame(for state: ShelfPresentationState) -> NSRect {
        guard let screen = preferredScreen() else { return panel.frame }
        positionedScreenNumber = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        if let notchSensorFrame = notchSensorFrame(for: screen), state == .collapsed {
            usesNotchSensor = true
            return notchSensorFrame
        }

        usesNotchSensor = false
        let visibleFrame = screen.visibleFrame
        let requestedSize = state.isExpanded ? expandedSize : collapsedSize
        let size = NSSize(
            width: min(requestedSize.width, visibleFrame.width - 24),
            height: min(requestedSize.height, visibleFrame.height - 24)
        )
        let x = visibleFrame.midX - size.width / 2
        let y = visibleFrame.maxY - size.height
        return NSRect(origin: NSPoint(x: x, y: y), size: size)
    }

    private func notchSensorFrame(for screen: NSScreen) -> NSRect? {
        guard let leftArea = screen.auxiliaryTopLeftArea,
              let rightArea = screen.auxiliaryTopRightArea else { return nil }
        let width = rightArea.minX - leftArea.maxX
        guard width > 40, screen.safeAreaInsets.top > 0 else { return nil }

        let bottom = min(screen.visibleFrame.maxY - 4, leftArea.minY)
        return NSRect(
            x: leftArea.maxX,
            y: bottom,
            width: width,
            height: screen.frame.maxY - bottom
        )
    }

    private func preferredScreen() -> NSScreen? {
        guard settings.followsMouseScreen else { return NSScreen.main ?? NSScreen.screens.first }
        let mouseLocation = NSEvent.mouseLocation
        return NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
    }

    private func followMouseScreenIfNeeded() {
        guard settings.followsMouseScreen,
              presentationState == .collapsed,
              isVisible,
              let screen = preferredScreen() else { return }
        let screenNumber = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        guard screenNumber != positionedScreenNumber else { return }
        panel.setFrame(frame(for: .collapsed), display: true)
    }

    private func animatePanel(to frame: NSRect) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(frame, display: true)
        }
    }

    private func cancelHoverExpansion() {
        hoverExpandWorkItem?.cancel()
        hoverExpandWorkItem = nil
    }

    @objc private func screenParametersDidChange(_ notification: Notification) {
        reposition(animated: false)
    }
}
