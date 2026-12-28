import AdAstraCore
import Foundation

enum PhotoCredits {
  static let title = "Photo Credits"
  static let changes = "Some photos are cropped, darkened, or shown with a title."

  @MainActor
  static func page(in catalog: CatalogStore) -> String {
    page(catalog.photos.photos ?? [], isMissing: catalog.lacksPhotos)
  }

  /// The page in the marks that `PolicyText` draws: the title, a word on changes, then each photo as a heading over its lines.
  static func page(_ photos: [Photo], isMissing: Bool) -> String {
    let own = SettingsPicture.photo
    let all = [own] + photos.filter { $0.id != own.id }
    return (["# \(title)", changes] + (isMissing ? [TroubleRules.couldNotCheck] : []) + all.map(row)).joined(separator: "\n\n")
  }

  static func row(_ photo: Photo) -> String {
    let changes = photo.changes.map { $0.prefix(1).uppercased() + $0.dropFirst() }
    let lines = [photo.caption, photo.credit, changes, photo.pageURL.map(readable), photo.licenceURL.map(readable)]
    return "## " + lines.compactMap(\.self).joined(separator: "\n")
  }

  /// The address as a person would type it.
  private static func readable(_ url: URL) -> String {
    let address = url.absoluteString
    let decoded = address.removingPercentEncoding ?? address
    let isOneWord = decoded.rangeOfCharacter(from: .whitespacesAndNewlines.union(.controlCharacters)) == nil
    return String((isOneWord ? decoded : address).trimmingPrefix("https://"))
  }
}

private extension CatalogStore {
  var lacksPhotos: Bool {
    guard photos.photos == nil else { return false }
    return switch state {
    case .noConnection, .unavailable, .ready(_, .saved): true
    case .waiting, .ready(_, .fresh): photos.hasFailed
    }
  }
}
