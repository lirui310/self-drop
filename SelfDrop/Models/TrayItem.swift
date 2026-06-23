import Foundation
import UniformTypeIdentifiers

struct TrayItem: Identifiable, Codable, Equatable {
    let id: UUID
    var fallbackPath: String
    var displayName: String
    var isDirectory: Bool
    var contentTypeIdentifier: String?
    var addedAt: Date

    init(url: URL) {
        let normalizedURL = url.standardizedFileURL
        id = UUID()
        fallbackPath = normalizedURL.path
        displayName = normalizedURL.lastPathComponent
        let values = try? normalizedURL.resourceValues(forKeys: [.isDirectoryKey, .contentTypeKey])
        isDirectory = values?.isDirectory ?? false
        contentTypeIdentifier = values?.contentType?.identifier
        addedAt = Date()
    }

    func resolvedURL() -> URL? {
        guard !fallbackPath.isEmpty else { return nil }
        return URL(fileURLWithPath: fallbackPath).standardizedFileURL
    }

    var isAvailable: Bool {
        guard let url = resolvedURL() else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }
}
