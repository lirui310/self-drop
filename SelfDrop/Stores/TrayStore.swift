import AppKit
import Combine
import Foundation

@MainActor
final class TrayStore: ObservableObject {
    static let shared = TrayStore()

    @Published private(set) var trays: [Tray] = []
    @Published var activeTrayID: UUID?
    @Published private(set) var selectedItemIDs: Set<UUID> = []
    @Published private(set) var lastError: String?

    private struct PersistenceEnvelope: Codable {
        var schemaVersion: Int
        var activeTrayID: UUID?
        var trays: [Tray]
    }

    private let persistenceURL: URL
    private var saveWorkItem: DispatchWorkItem?
    private var lastSelectedItemID: UUID?
    private var availabilityMonitoringTask: Task<Void, Never>?

    init(persistenceURL: URL? = nil) {
        self.persistenceURL = persistenceURL ?? Self.defaultPersistenceURL
        load()
    }

    var activeTray: Tray? {
        guard let activeTrayID else { return trays.first }
        return trays.first(where: { $0.id == activeTrayID }) ?? trays.first
    }

    var selectedItems: [TrayItem] {
        guard let activeTray else { return [] }
        return activeTray.items.filter { selectedItemIDs.contains($0.id) }
    }

    @discardableResult
    func addURLs(_ urls: [URL]) -> Int {
        ensureDefaultTray()
        guard let trayIndex = activeTrayIndex else { return 0 }

        let existingPaths = Set(trays[trayIndex].items.compactMap {
            $0.resolvedURL()?.standardizedFileURL.path
        })
        var seenPaths = existingPaths
        var addedItems: [TrayItem] = []

        for url in urls where url.isFileURL {
            let normalizedURL = url.standardizedFileURL
            let path = normalizedURL.path
            guard FileManager.default.fileExists(atPath: path), !seenPaths.contains(path) else {
                continue
            }
            seenPaths.insert(path)
            addedItems.append(TrayItem(url: normalizedURL))
        }

        guard !addedItems.isEmpty else { return 0 }
        trays[trayIndex].items.append(contentsOf: addedItems)
        trays[trayIndex].updatedAt = Date()
        selectedItemIDs = Set(addedItems.map(\.id))
        lastSelectedItemID = addedItems.last?.id
        scheduleSave()
        return addedItems.count
    }

    func createTray() {
        let usedNames = Set(trays.map(\.name))
        var number = trays.count + 1
        while usedNames.contains("托盘 \(number)") { number += 1 }
        let tray = Tray(name: "托盘 \(number)")
        trays.append(tray)
        activeTrayID = tray.id
        clearSelection()
        scheduleSave()
    }

    func activateTray(_ id: UUID) {
        guard trays.contains(where: { $0.id == id }) else { return }
        activeTrayID = id
        clearSelection()
        scheduleSave()
    }

    func renameTray(_ id: UUID, to proposedName: String) {
        guard let index = trays.firstIndex(where: { $0.id == id }) else { return }
        let name = proposedName.trimmingCharacters(in: .whitespacesAndNewlines)
        trays[index].name = name.isEmpty ? "托盘 \(index + 1)" : name
        trays[index].updatedAt = Date()
        scheduleSave()
    }

    func deleteTray(_ id: UUID) {
        guard trays.count > 1, let index = trays.firstIndex(where: { $0.id == id }) else { return }
        trays.remove(at: index)
        if activeTrayID == id {
            activeTrayID = trays[min(index, trays.count - 1)].id
        }
        clearSelection()
        scheduleSave()
    }

    func clearActiveTray() {
        guard let index = activeTrayIndex else { return }
        trays[index].items.removeAll()
        trays[index].updatedAt = Date()
        clearSelection()
        scheduleSave()
    }

    func removeSelectedItems() {
        removeItems(withIDs: selectedItemIDs)
    }

    func removeItems(withIDs ids: Set<UUID>) {
        guard !ids.isEmpty, let index = activeTrayIndex else { return }
        trays[index].items.removeAll { ids.contains($0.id) }
        trays[index].updatedAt = Date()
        selectedItemIDs.subtract(ids)
        if let lastSelectedItemID, ids.contains(lastSelectedItemID) {
            self.lastSelectedItemID = nil
        }
        scheduleSave()
    }

    func selectItem(_ id: UUID, modifiers: NSEvent.ModifierFlags) {
        guard let activeTray, let clickedIndex = activeTray.items.firstIndex(where: { $0.id == id }) else { return }

        if modifiers.contains(.shift),
           let lastSelectedItemID,
           let anchorIndex = activeTray.items.firstIndex(where: { $0.id == lastSelectedItemID }) {
            let range = min(anchorIndex, clickedIndex)...max(anchorIndex, clickedIndex)
            let rangeIDs = Set(range.map { activeTray.items[$0].id })
            if modifiers.contains(.command) {
                selectedItemIDs.formUnion(rangeIDs)
            } else {
                selectedItemIDs = rangeIDs
            }
        } else if modifiers.contains(.command) {
            if selectedItemIDs.contains(id) {
                selectedItemIDs.remove(id)
            } else {
                selectedItemIDs.insert(id)
            }
            lastSelectedItemID = id
        } else {
            selectedItemIDs = [id]
            lastSelectedItemID = id
        }
    }

    func clearSelection() {
        selectedItemIDs.removeAll()
        lastSelectedItemID = nil
    }

    func selectAllItems() {
        guard let activeTray else { return }
        selectedItemIDs = Set(activeTray.items.map(\.id))
        lastSelectedItemID = activeTray.items.last?.id
    }

    func setSelection(_ itemIDs: Set<UUID>) {
        guard let activeTray else {
            clearSelection()
            return
        }
        let validIDs = Set(activeTray.items.map(\.id))
        selectedItemIDs = itemIDs.intersection(validIDs)
        lastSelectedItemID = activeTray.items.last(where: { selectedItemIDs.contains($0.id) })?.id
    }

    func itemsForDragging(startingWith itemID: UUID) -> [TrayItem] {
        guard let activeTray else { return [] }
        if !selectedItemIDs.contains(itemID) {
            selectedItemIDs = [itemID]
            lastSelectedItemID = itemID
        }
        return activeTray.items.filter { selectedItemIDs.contains($0.id) && $0.isAvailable }
    }

    func completeDrag(itemIDs: Set<UUID>, operation: NSDragOperation) {
        if operation.contains(.move) {
            removeItems(withIDs: itemIDs)
        }
    }

    func startMonitoringAvailability() {
        guard availabilityMonitoringTask == nil else { return }
        removeUnavailableItems()
        availabilityMonitoringTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { break }
                await self?.pruneUnavailableItemsOffMain()
            }
        }
    }

    func stopMonitoringAvailability() {
        availabilityMonitoringTask?.cancel()
        availabilityMonitoringTask = nil
    }

    func removeUnavailableItems() {
        applyRemovals(Self.unavailableItemIDs(in: trays))
    }

    /// 在后台线程做文件系统探测，再回到主线程应用删除，避免每秒一次的可用性轮询阻塞 UI。
    private func pruneUnavailableItemsOffMain() async {
        let snapshot = trays
        let unavailableByTray = await Task.detached(priority: .utility) {
            Self.unavailableItemIDs(in: snapshot)
        }.value
        applyRemovals(unavailableByTray)
    }

    nonisolated private static func unavailableItemIDs(in trays: [Tray]) -> [UUID: Set<UUID>] {
        var result: [UUID: Set<UUID>] = [:]
        for tray in trays {
            let ids = Set(tray.items.lazy.filter { !$0.isAvailable }.map(\.id))
            if !ids.isEmpty { result[tray.id] = ids }
        }
        return result
    }

    private func applyRemovals(_ unavailableByTray: [UUID: Set<UUID>]) {
        guard !unavailableByTray.isEmpty else { return }
        var removedIDs: Set<UUID> = []
        var didChange = false

        for trayIndex in trays.indices {
            guard let ids = unavailableByTray[trays[trayIndex].id], !ids.isEmpty else { continue }
            let countBefore = trays[trayIndex].items.count
            trays[trayIndex].items.removeAll { ids.contains($0.id) }
            guard trays[trayIndex].items.count != countBefore else { continue }
            trays[trayIndex].updatedAt = Date()
            removedIDs.formUnion(ids)
            didChange = true
        }

        if didChange {
            selectedItemIDs.subtract(removedIDs)
            if let lastSelectedItemID, removedIDs.contains(lastSelectedItemID) {
                self.lastSelectedItemID = nil
            }
            scheduleSave()
        }
    }

    func saveNow() {
        saveWorkItem?.cancel()
        let envelope = PersistenceEnvelope(schemaVersion: 1, activeTrayID: activeTrayID, trays: trays)
        do {
            let directory = persistenceURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try JSONEncoder.selfDropEncoder.encode(envelope)
            try data.write(to: persistenceURL, options: .atomic)
            lastError = nil
        } catch {
            lastError = "无法保存托盘：\(error.localizedDescription)"
        }
    }

    func clearError() {
        lastError = nil
    }

    private var activeTrayIndex: Int? {
        guard let activeTrayID else { return trays.indices.first }
        return trays.firstIndex(where: { $0.id == activeTrayID }) ?? trays.indices.first
    }

    private func ensureDefaultTray() {
        guard trays.isEmpty else {
            if activeTrayID == nil { activeTrayID = trays[0].id }
            return
        }
        let tray = Tray(name: "托盘 1")
        trays = [tray]
        activeTrayID = tray.id
    }

    private func load() {
        defer { ensureDefaultTray() }
        guard let data = try? Data(contentsOf: persistenceURL) else { return }
        do {
            let envelope = try JSONDecoder.selfDropDecoder.decode(PersistenceEnvelope.self, from: data)
            guard envelope.schemaVersion == 1 else {
                lastError = "托盘数据版本无法识别，已创建新托盘。"
                return
            }
            trays = envelope.trays
            activeTrayID = envelope.activeTrayID
            if !trays.contains(where: { $0.id == activeTrayID }) {
                activeTrayID = trays.first?.id
            }
        } catch {
            lastError = "无法恢复托盘：\(error.localizedDescription)"
        }
    }

    private func scheduleSave() {
        saveWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            Task { @MainActor in self?.saveNow() }
        }
        saveWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: workItem)
    }

    private static var defaultPersistenceURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("SelfDrop", isDirectory: true)
            .appendingPathComponent("trays.json")
    }
}

private extension JSONEncoder {
    static var selfDropEncoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}

private extension JSONDecoder {
    static var selfDropDecoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
