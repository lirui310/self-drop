import AppKit
import XCTest
@testable import SelfDrop

@MainActor
final class TrayStoreTests: XCTestCase {
    func testStartsWithOneDefaultTray() {
        let location = temporaryRoot().appendingPathComponent("trays.json")
        let store = TrayStore(persistenceURL: location)

        XCTAssertEqual(store.trays.count, 1)
        XCTAssertEqual(store.activeTray?.name, "托盘 1")
        XCTAssertTrue(store.activeTray?.items.isEmpty == true)
    }

    func testAddingFilesDeduplicatesAndPersists() throws {
        let root = temporaryRoot()
        let first = try makeFile(named: "first.txt", in: root)
        let second = try makeFile(named: "second.txt", in: root)
        let persistenceURL = root.appendingPathComponent("trays.json")
        let store = TrayStore(persistenceURL: persistenceURL)

        XCTAssertEqual(store.addURLs([first, first, second]), 2)
        XCTAssertEqual(store.activeTray?.items.count, 2)
        store.saveNow()

        let restored = TrayStore(persistenceURL: persistenceURL)
        XCTAssertEqual(restored.activeTray?.items.count, 2)
        XCTAssertEqual(Set(restored.activeTray?.items.map(\.displayName) ?? []), ["first.txt", "second.txt"])
    }

    func testMultipleTraysRenameAndDelete() {
        let store = TrayStore(persistenceURL: temporaryRoot().appendingPathComponent("trays.json"))
        store.createTray()
        let secondID = try! XCTUnwrap(store.activeTrayID)
        store.renameTray(secondID, to: "工作")

        XCTAssertEqual(store.trays.count, 2)
        XCTAssertEqual(store.activeTray?.name, "工作")

        store.deleteTray(secondID)
        XCTAssertEqual(store.trays.count, 1)
        store.deleteTray(store.trays[0].id)
        XCTAssertEqual(store.trays.count, 1, "至少要保留一个托盘")
    }

    func testCopyKeepsReferenceAndMoveRemovesIt() throws {
        let root = temporaryRoot()
        let file = try makeFile(named: "move-me.txt", in: root)
        let store = TrayStore(persistenceURL: root.appendingPathComponent("trays.json"))
        store.addURLs([file])
        let itemID = try XCTUnwrap(store.activeTray?.items.first?.id)

        store.selectItem(itemID, modifiers: [])
        store.completeDrag(itemIDs: [itemID], operation: .copy)
        XCTAssertEqual(store.activeTray?.items.count, 1)

        store.completeDrag(itemIDs: [itemID], operation: .move)
        XCTAssertTrue(store.activeTray?.items.isEmpty == true)
    }

    func testRemovingSelectionNeverDeletesDiskFile() throws {
        let root = temporaryRoot()
        let file = try makeFile(named: "keep-me.txt", in: root)
        let store = TrayStore(persistenceURL: root.appendingPathComponent("trays.json"))
        store.addURLs([file])
        let itemID = try XCTUnwrap(store.activeTray?.items.first?.id)

        store.selectItem(itemID, modifiers: [])
        store.removeSelectedItems()

        XCTAssertTrue(store.activeTray?.items.isEmpty == true)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
    }

    func testExternallyMovedOrDeletedFilesAreAutomaticallyRemoved() throws {
        let root = temporaryRoot()
        let movedFile = try makeFile(named: "move-outside.txt", in: root)
        let deletedFile = try makeFile(named: "delete-outside.txt", in: root)
        let store = TrayStore(persistenceURL: root.appendingPathComponent("trays.json"))
        store.addURLs([movedFile, deletedFile])

        let newLocation = root.appendingPathComponent("moved.txt")
        try FileManager.default.moveItem(at: movedFile, to: newLocation)
        try FileManager.default.removeItem(at: deletedFile)
        store.removeUnavailableItems()

        XCTAssertTrue(store.activeTray?.items.isEmpty == true)
        XCTAssertTrue(FileManager.default.fileExists(atPath: newLocation.path), "只移除引用，不影响被外部移动后的文件")
    }

    func testCommandShiftAndSelectAllSelection() throws {
        let root = temporaryRoot()
        let files = try (1...4).map { try makeFile(named: "\($0).txt", in: root) }
        let store = TrayStore(persistenceURL: root.appendingPathComponent("trays.json"))
        store.addURLs(files)
        let ids = try XCTUnwrap(store.activeTray?.items.map(\.id))

        store.clearSelection()
        store.selectItem(ids[0], modifiers: [])
        store.selectItem(ids[2], modifiers: .command)
        XCTAssertEqual(store.selectedItemIDs, [ids[0], ids[2]])

        store.clearSelection()
        store.selectItem(ids[0], modifiers: [])
        store.selectItem(ids[3], modifiers: .shift)
        XCTAssertEqual(store.selectedItemIDs, Set(ids), "首项后 Shift 点击末项应选择整个范围")

        store.clearSelection()
        store.selectAllItems()
        XCTAssertEqual(store.selectedItemIDs, Set(ids))
    }

    private func temporaryRoot() -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("SelfDropTests", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try! FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return root
    }

    private func makeFile(named name: String, in directory: URL) throws -> URL {
        let url = directory.appendingPathComponent(name)
        try Data(name.utf8).write(to: url)
        return url
    }
}
