import AppKit
import SwiftUI

struct ShelfRootView: View {
    @ObservedObject var store: TrayStore
    @ObservedObject var panelController: ShelfPanelController

    var body: some View {
        Group {
            if panelController.presentationState.isExpanded {
                ExpandedShelfView(store: store, panelController: panelController)
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
            } else {
                CollapsedShelfView(panelController: panelController)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeOut(duration: 0.14), value: panelController.presentationState)
    }
}

private struct CollapsedShelfView: View {
    @ObservedObject var panelController: ShelfPanelController

    var body: some View {
        Group {
            if panelController.usesNotchSensor {
                Color.black.opacity(0.001)
                    .overlay(alignment: .bottom) {
                        Capsule()
                            .fill(Color.white.opacity(0.10))
                            .frame(width: 34, height: 2)
                            .padding(.bottom, 1)
                    }
            } else {
                ZStack {
                    Capsule()
                        .fill(Color.secondary.opacity(0.55))
                        .frame(width: 30, height: 2)
                }
                .glassEffect(.regular.interactive(), in: Capsule(style: .continuous))
                .shadow(color: .black.opacity(0.16), radius: 5, y: 2)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { panelController.showExpanded() }
        .accessibilityLabel("SelfDrop 托盘感应区")
        .accessibilityAddTraits(.isButton)
    }
}

private struct ExpandedShelfView: View {
    @ObservedObject var store: TrayStore
    @ObservedObject var panelController: ShelfPanelController

    @State private var editingTrayID: UUID?
    @State private var renameText = ""
    @State private var pendingDeleteTrayID: UUID?
    @State private var showClearConfirmation = false

    var body: some View {
        GlassEffectContainer(spacing: 10) {
            VStack(spacing: 0) {
                header

                Divider()
                    .opacity(0.42)

                content

                if let error = store.lastError {
                    errorBanner(error)
                }
            }
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: .black.opacity(0.22), radius: 22, y: 10)
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(.white.opacity(0.18), lineWidth: 0.8)
            }
        }
        .padding(6)
        .overlay {
            confirmationOverlay
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(store.trays) { tray in
                        trayTab(tray)
                    }
                }
                .padding(.vertical, 1)
            }

            Divider()
                .frame(height: 20)

            Button {
                store.createTray()
            } label: {
                Image(systemName: "plus")
            }
            .buttonStyle(.glass)
            .controlSize(.small)
            .help("新建托盘")

            Button {
                pendingDeleteTrayID = store.activeTrayID
            } label: {
                Image(systemName: "minus.square")
            }
            .buttonStyle(.glass)
            .controlSize(.small)
            .disabled(store.trays.count <= 1)
            .help("删除当前托盘")

            Button {
                store.removeSelectedItems()
            } label: {
                Image(systemName: "minus.circle")
            }
            .buttonStyle(.glass)
            .controlSize(.small)
            .disabled(store.selectedItemIDs.isEmpty)
            .help("移除所选引用")

            Button {
                showClearConfirmation = true
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.glass)
            .controlSize(.small)
            .disabled(store.activeTray?.items.isEmpty != false)
            .help("清空当前托盘")

            Button {
                panelController.collapse()
            } label: {
                Image(systemName: "chevron.up")
            }
            .buttonStyle(.glass)
            .controlSize(.small)
            .help("收起")
        }
        .font(.system(size: 13, weight: .medium))
        .padding(.horizontal, 14)
        .frame(height: 44)
    }

    @ViewBuilder
    private func trayTab(_ tray: Tray) -> some View {
        if editingTrayID == tray.id {
            TextField("托盘名称", text: $renameText)
                .textFieldStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 10)
                .frame(width: 110, height: 28)
                .glassEffect(.clear.interactive(), in: Capsule())
                .onSubmit { commitRename(tray.id) }
                .onExitCommand { editingTrayID = nil }
        } else {
            Button {
                store.activateTray(tray.id)
            } label: {
                HStack(spacing: 5) {
                    Text(tray.name)
                        .lineLimit(1)
                    if !tray.items.isEmpty {
                        Text("\(tray.items.count)")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(.quaternary, in: Capsule())
                    }
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(store.activeTrayID == tray.id ? .primary : .secondary)
                .padding(.horizontal, 10)
                .frame(height: 28)
                .glassEffect(trayGlass(for: tray), in: Capsule())
            }
            .buttonStyle(.plain)
            .contextMenu {
                Button("重命名") {
                    renameText = tray.name
                    editingTrayID = tray.id
                }
                Button("删除托盘", role: .destructive) {
                    pendingDeleteTrayID = tray.id
                }
                .disabled(store.trays.count <= 1)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if let tray = store.activeTray, !tray.items.isEmpty {
            TrayItemsScrollView(tray: tray, store: store, panelController: panelController)
        } else {
            VStack(spacing: 9) {
                Image(systemName: "arrow.down.doc")
                    .font(.system(size: 30, weight: .light))
                    .foregroundStyle(.secondary)
                Text("把文件拖到这里暂存")
                    .font(.system(size: 14, weight: .semibold))
                Text("原文件不会被复制或移动")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(message)
                .lineLimit(1)
            Spacer()
            Button("关闭") { store.clearError() }
                .buttonStyle(.plain)
        }
        .font(.system(size: 11))
        .padding(.horizontal, 14)
        .frame(height: 28)
        .background(Color.orange.opacity(0.08))
    }

    @ViewBuilder
    private var confirmationOverlay: some View {
        if pendingDeleteTrayID != nil || showClearConfirmation {
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.black.opacity(0.18))
                    .contentShape(Rectangle())

                VStack(spacing: 10) {
                    Image(systemName: pendingDeleteTrayID != nil ? "rectangle.stack.badge.minus" : "trash")
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(.orange)

                    Text(confirmationTitle)
                        .font(.system(size: 14, weight: .semibold))

                    Text("只会移除引用，不会删除磁盘上的文件。")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)

                    HStack(spacing: 10) {
                        Button("取消") {
                            pendingDeleteTrayID = nil
                            showClearConfirmation = false
                        }
                        .keyboardShortcut(.cancelAction)

                        Button(pendingDeleteTrayID != nil ? "删除托盘" : "清空托盘", role: .destructive) {
                            performConfirmedAction()
                        }
                        .keyboardShortcut(.defaultAction)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 18)
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(.white.opacity(0.14))
                }
                .shadow(color: .black.opacity(0.28), radius: 18, y: 8)
            }
            .padding(6)
            .zIndex(20)
        }
    }

    private var confirmationTitle: String {
        if let pendingDeleteTrayID,
           let tray = store.trays.first(where: { $0.id == pendingDeleteTrayID }) {
            return "删除“\(tray.name)”？"
        }
        return "清空当前托盘？"
    }

    private func performConfirmedAction() {
        if let pendingDeleteTrayID {
            store.deleteTray(pendingDeleteTrayID)
        } else if showClearConfirmation {
            store.clearActiveTray()
        }
        pendingDeleteTrayID = nil
        showClearConfirmation = false
    }

    private func commitRename(_ id: UUID) {
        store.renameTray(id, to: renameText)
        editingTrayID = nil
    }

    private func trayGlass(for tray: Tray) -> Glass {
        if store.activeTrayID == tray.id {
            return .regular.tint(Color.accentColor.opacity(0.16)).interactive()
        }
        return .clear.interactive()
    }
}

private struct TrayItemsScrollView: View {
    let tray: Tray
    @ObservedObject var store: TrayStore
    let panelController: ShelfPanelController

    @State private var marqueeStart: CGPoint?
    @State private var marqueeCurrent: CGPoint?
    @State private var selectionBeforeMarquee: Set<UUID> = []

    private let cardWidth: CGFloat = 112
    private let cardHeight: CGFloat = 158
    private let spacing: CGFloat = 10
    private let horizontalPadding: CGFloat = 14
    private let verticalPadding: CGFloat = 12

    var body: some View {
        GeometryReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                ZStack(alignment: .topLeading) {
                    Color.clear

                    LazyHStack(spacing: spacing) {
                        ForEach(tray.items) { item in
                            TrayItemCard(
                                item: item,
                                isSelected: store.selectedItemIDs.contains(item.id),
                                store: store,
                                panelController: panelController
                            )
                        }
                    }
                    .padding(.horizontal, horizontalPadding)
                    .padding(.vertical, verticalPadding)

                    if let marqueeRect {
                        Rectangle()
                            .fill(Color.accentColor.opacity(0.10))
                            .overlay {
                                Rectangle()
                                    .stroke(Color.accentColor.opacity(0.85), lineWidth: 1)
                            }
                            .frame(width: marqueeRect.width, height: marqueeRect.height)
                            .offset(x: marqueeRect.minX, y: marqueeRect.minY)
                            .allowsHitTesting(false)
                    }
                }
                .frame(
                    width: max(contentWidth, proxy.size.width),
                    height: proxy.size.height,
                    alignment: .topLeading
                )
                .contentShape(Rectangle())
                .simultaneousGesture(marqueeGesture)
            }
            .scrollDisabled(marqueeStart != nil)
        }
    }

    private var contentWidth: CGFloat {
        let count = CGFloat(tray.items.count)
        let gaps = CGFloat(max(tray.items.count - 1, 0))
        return horizontalPadding * 2 + count * cardWidth + gaps * spacing + 100
    }

    private var marqueeRect: CGRect? {
        guard let start = marqueeStart, let current = marqueeCurrent else { return nil }
        return CGRect(
            x: min(start.x, current.x),
            y: min(start.y, current.y),
            width: abs(current.x - start.x),
            height: abs(current.y - start.y)
        )
    }

    private var marqueeGesture: some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .local)
            .onChanged { value in
                if marqueeStart == nil {
                    guard !isInsideCard(value.startLocation) else { return }
                    marqueeStart = value.startLocation
                    marqueeCurrent = value.location
                    let modifiers = NSEvent.modifierFlags.intersection(.deviceIndependentFlagsMask)
                    selectionBeforeMarquee = modifiers.contains(.command) ? store.selectedItemIDs : []
                } else {
                    marqueeCurrent = value.location
                }

                guard let rect = marqueeRect else { return }
                let hitIDs = Set(tray.items.enumerated().compactMap { index, item in
                    rect.intersects(cardFrame(at: index)) ? item.id : nil
                })
                store.setSelection(selectionBeforeMarquee.union(hitIDs))
            }
            .onEnded { _ in
                marqueeStart = nil
                marqueeCurrent = nil
                selectionBeforeMarquee.removeAll()
            }
    }

    private func isInsideCard(_ point: CGPoint) -> Bool {
        tray.items.indices.contains { cardFrame(at: $0).contains(point) }
    }

    private func cardFrame(at index: Int) -> CGRect {
        CGRect(
            x: horizontalPadding + CGFloat(index) * (cardWidth + spacing),
            y: verticalPadding,
            width: cardWidth,
            height: cardHeight
        )
    }
}

private struct TrayItemCard: View {
    let item: TrayItem
    let isSelected: Bool
    let store: TrayStore
    let panelController: ShelfPanelController

    var body: some View {
        // 每次渲染只探测一次磁盘可用性，避免一张卡片重复多次同步 stat。
        let available = item.isAvailable
        return cardContent(available: available)
            .padding(8)
            .frame(width: 112, height: 158)
            .glassEffect(cardGlass, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(cardBorder)
            .opacity(available ? 1 : 0.68)
            .overlay(dragOverlay)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(item.displayName)，\(available ? "可用" : "已失效")")
    }

    private func cardContent(available: Bool) -> some View {
        VStack(spacing: 7) {
            ThumbnailView(item: item)
                .frame(width: 84, height: 84)

            Text(item.displayName)
                .font(.system(size: 11, weight: .medium))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 28, alignment: .top)

            HStack(spacing: 4) {
                Image(systemName: available ? (item.isDirectory ? "folder" : "doc") : "exclamationmark.triangle")
                Text(available ? (item.isDirectory ? "文件夹" : "文件") : "已失效")
            }
            .font(.system(size: 9, weight: .medium))
            .foregroundStyle(available ? Color(nsColor: .secondaryLabelColor) : .orange)
        }
    }

    private var cardBorder: some View {
        RoundedRectangle(cornerRadius: 13, style: .continuous)
            .strokeBorder(
                isSelected ? Color.accentColor.opacity(0.8) : Color.white.opacity(0.07),
                lineWidth: isSelected ? 1.5 : 1
            )
    }

    private var dragOverlay: some View {
        FileDragSourceOverlay(itemID: item.id, store: store, panelController: panelController)
    }

    private var cardGlass: Glass {
        if isSelected {
            return .regular.tint(Color.accentColor.opacity(0.18)).interactive()
        }
        return .clear.interactive()
    }
}

private struct ThumbnailView: View {
    let item: TrayItem
    @State private var image: NSImage?

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } else {
                Image(systemName: item.isDirectory ? "folder.fill" : "doc.fill")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .foregroundStyle(item.isDirectory ? Color.accentColor : .secondary)
                    .padding(12)
            }
        }
        .onAppear(perform: loadThumbnail)
    }

    private func loadThumbnail() {
        guard image == nil, item.isAvailable, let url = item.resolvedURL() else { return }
        ThumbnailService.shared.thumbnail(for: url, size: CGSize(width: 128, height: 128)) { thumbnail in
            image = thumbnail
        }
    }
}
