import AppKit
import SwiftUI

final class ShelfHostingView: NSHostingView<ShelfRootView> {
    private let store: TrayStore
    private unowned let panelController: ShelfPanelController
    private var acceptedDrop = false
    private var hoverTrackingArea: NSTrackingArea?

    init(rootView: ShelfRootView, store: TrayStore, panelController: ShelfPanelController) {
        self.store = store
        self.panelController = panelController
        super.init(rootView: rootView)
        registerForDraggedTypes([.fileURL])
    }

    @available(*, unavailable)
    required init(rootView: ShelfRootView) {
        fatalError("Use init(rootView:store:panelController:)")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard panelController.presentationState != .draggingOut,
              !fileURLs(from: sender).isEmpty else { return [] }
        acceptedDrop = false
        panelController.beginDragHover()
        return .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard panelController.presentationState != .draggingOut,
              !fileURLs(from: sender).isEmpty else { return [] }
        return .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        guard !acceptedDrop else { return }
        panelController.endDragHover()
    }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        !fileURLs(from: sender).isEmpty
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = fileURLs(from: sender)
        guard !urls.isEmpty else { return false }
        acceptedDrop = true
        _ = store.addURLs(urls)
        panelController.finishDrop()
        return true
    }

    override func concludeDragOperation(_ sender: NSDraggingInfo?) {
        acceptedDrop = false
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverTrackingArea { removeTrackingArea(hoverTrackingArea) }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        hoverTrackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        if panelController.presentationState == .collapsed {
            panelController.collapsedHoverChanged(true)
        } else {
            panelController.pointerEntered()
        }
    }

    override func mouseExited(with event: NSEvent) {
        if panelController.presentationState == .collapsed {
            panelController.collapsedHoverChanged(false)
        } else {
            panelController.pointerExited()
        }
    }

    private func fileURLs(from draggingInfo: NSDraggingInfo) -> [URL] {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        let objects = draggingInfo.draggingPasteboard.readObjects(
            forClasses: [NSURL.self],
            options: options
        ) as? [NSURL]
        return objects?.map { $0 as URL }.filter(\.isFileURL) ?? []
    }
}
