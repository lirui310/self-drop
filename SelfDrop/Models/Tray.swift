import Foundation

struct Tray: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var items: [TrayItem]
    var createdAt: Date
    var updatedAt: Date

    init(name: String) {
        id = UUID()
        self.name = name
        items = []
        createdAt = Date()
        updatedAt = Date()
    }
}

