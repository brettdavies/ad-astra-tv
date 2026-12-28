import Foundation

enum PhotoBuilder {
  static let address = "\(ManifestBuilder.serverRoot)/photos.json"
  static let url = URL(string: address)!

  static func photo(_ id: String, _ changes: [String: Any] = [:]) -> [String: Any] {
    let photo: [String: Any] = [
      "id": id, "url": "\(ManifestBuilder.serverRoot)/photos/\(id).jpg", "credit": "Photo: A. Tester",
      "author": "A. Tester", "licence": "Public domain", "licenceUrl": NSNull(),
      "pageUrl": "https://pictures.example/\(id)", "changes": "cropped", "pictured": "Crew-9 Mission",
      "takenMonth": "2024-09",
    ]
    return photo.merging(changes) { $1 }
  }

  static func file(_ photos: [Any]) -> Data {
    do {
      return try JSONSerialization.data(withJSONObject: ["schemaVersion": 1, "photos": photos])
    } catch {
      fatalError("the photo list is not valid JSON: \(error)")
    }
  }

  static func manifest(naming ids: [String], address: String? = address) -> Data {
    ManifestBuilder.manifest(
      launches: [["id": "l1", "title": "One", "photos": ids]],
      top: ["generatedAt": "2026-12-23T19:59:00Z", "photos": address]
    )
  }
}
