import AppKit
import SwiftUI

struct FileDragSourceOverlay: NSViewRepresentable {
    let itemID: UUID
    let store: TrayStore
    let panelController: ShelfPanelController

    func makeNSView(context: Context) -> FileDragSourceNSView {
        let view = FileDragSourceNSView()
        configure(view)
        return view
    }

    func updateNSView(_ nsView: FileDragSourceNSView, context: Context) {
        configure(nsView)
    }

    private func configure(_ view: FileDragSourceNSView) {
        view.itemID = itemID
        view.selectAction = { [weak store] id, modifiers in
            store?.selectItem(id, modifiers: modifiers)
        }
        view.itemsAction = { [weak store] id in
            store?.itemsForDragging(startingWith: id) ?? []
        }
        view.isSelectedAction = { [weak store] id in
            store?.selectedItemIDs.contains(id) ?? false
        }
        view.dragBeganAction = { [weak panelController] in
            panelController?.beginDraggingOut()
        }
        view.dragEndedAction = { [weak store, weak panelController] ids, operation in
            store?.completeDrag(itemIDs: ids, operation: operation)
            panelController?.finishDraggingOut()
        }
        view.deleteAction = { [weak store] in store?.removeSelectedItems() }
        view.selectAllAction = { [weak store] in store?.selectAllItems() }
        view.escapeAction = { [weak panelController] in panelController?.collapse() }
    }
}

final class FileDragSourceNSView: NSView, NSDraggingSource {
    var itemID = UUID()
    var selectAction: ((UUID, NSEvent.ModifierFlags) -> Void)?
    var itemsAction: ((UUID) -> [TrayItem])?
    var isSelectedAction: ((UUID) -> Bool)?
    var dragBeganAction: (() -> Void)?
    var dragEndedAction: ((Set<UUID>, NSDragOperation) -> Void)?
    var deleteAction: (() -> Void)?
    var selectAllAction: (() -> Void)?
    var escapeAction: (() -> Void)?

    private var mouseDownPoint: NSPoint?
    private var didBeginDrag = false
    private var pendingSelectionCommit = false
    private var draggedItemIDs: Set<UUID> = []

    override var acceptsFirstResponder: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        mouseDownPoint = convert(event.locationInWindow, from: nil)
        didBeginDrag = false
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let isPlainClick = modifiers.isDisjoint(with: [.command, .shift])
        if isPlainClick, isSelectedAction?(itemID) == true {
            // 按在已选中的项目上且无修饰键：推迟到 mouseUp（未发生拖拽时）再塌缩选区，
            // 这样用户可以一次拖出整组已选文件。
            pendingSelectionCommit = true
        } else {
            pendingSelectionCommit = false
            selectAction?(itemID, modifiers)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard !didBeginDrag, let mouseDownPoint else { return }
        let currentPoint = convert(event.locationInWindow, from: nil)
        guard hypot(currentPoint.x - mouseDownPoint.x, currentPoint.y - mouseDownPoint.y) >= 3 else { return }
        guard let sourceItems = itemsAction?(itemID), !sourceItems.isEmpty else { return }

        let resolvedItems = sourceItems.compactMap { item -> (TrayItem, URL)? in
            guard let url = item.resolvedURL(), FileManager.default.fileExists(atPath: url.path) else { return nil }
            return (item, url)
        }
        guard !resolvedItems.isEmpty else { return }

        didBeginDrag = true
        pendingSelectionCommit = false
        draggedItemIDs = Set(resolvedItems.map { $0.0.id })
        dragBeganAction?()

        let draggingItems = resolvedItems.enumerated().map { index, pair -> NSDraggingItem in
            let draggingItem = NSDraggingItem(pasteboardWriter: pair.1 as NSURL)
            let image = NSWorkspace.shared.icon(forFile: pair.1.path)
            let size = NSSize(width: 64, height: 64)
            let offset = CGFloat(min(index, 5)) * 3
            let origin = NSPoint(
                x: currentPoint.x - size.width / 2 + offset,
                y: currentPoint.y - size.height / 2 - offset
            )
            draggingItem.setDraggingFrame(NSRect(origin: origin, size: size), contents: image)
            return draggingItem
        }

        let session = beginDraggingSession(with: draggingItems, event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = true
        session.draggingFormation = resolvedItems.count > 1 ? .stack : .none
    }

    override func mouseUp(with event: NSEvent) {
        if pendingSelectionCommit, !didBeginDrag {
            // 在已选项目上点击但没有拖动：现在才把选区塌缩到这一项。
            selectAction?(itemID, [])
        }
        pendingSelectionCommit = false
        mouseDownPoint = nil
        didBeginDrag = false
    }

    override func keyDown(with event: NSEvent) {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if modifiers.contains(.command), event.charactersIgnoringModifiers?.lowercased() == "a" {
            selectAllAction?()
            return
        }

        switch event.keyCode {
        case 51, 117:
            deleteAction?()
        case 53:
            escapeAction?()
        default:
            super.keyDown(with: event)
        }
    }

    func draggingSession(
        _ session: NSDraggingSession,
        sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation {
        context == .outsideApplication ? [.move, .copy] : []
    }

    func ignoreModifierKeys(for session: NSDraggingSession) -> Bool { false }

    func draggingSession(
        _ session: NSDraggingSession,
        endedAt screenPoint: NSPoint,
        operation: NSDragOperation
    ) {
        dragEndedAction?(draggedItemIDs, operation)
        draggedItemIDs.removeAll()
        mouseDownPoint = nil
        didBeginDrag = false
    }
}
