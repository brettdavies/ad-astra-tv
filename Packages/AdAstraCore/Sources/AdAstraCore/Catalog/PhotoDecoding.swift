import Foundation

private struct RawPhotoList: Decodable {
  let photos: [Lossy<RawPhoto>]
}

private struct RawPhoto: Decodable {
  let id: String
  let url: String
  let credit: String
  let pageUrl: Lossy<String>?
  let licenceUrl: Lossy<String>?
  let changes: Lossy<String>?
  let pictured: Lossy<String>?
  let takenMonth: Lossy<String>?
}

extension CatalogDecoder {
  static let maxPhotos = 1000

  func decodePhotos(_ data: Data) throws -> [Photo] {
    guard data.count <= Self.maxBytes else { throw CatalogError.tooLarge }
    let decoder = JSONDecoder()
    guard (try? decoder.decode(RawVersion.self, from: data))?.schemaVersion == Self.supportedVersion else {
      throw CatalogError.unsupportedVersion
    }
    let raw = try decoder.decode(RawPhotoList.self, from: data)
    let photos = firstOfEachID(raw.photos.prefix(Self.maxPhotos).compactMap { $0.value.flatMap(photo) })
    guard !photos.isEmpty || raw.photos.isEmpty else { throw CatalogError.missingField("photos") }
    return photos
  }

  private func photo(_ raw: RawPhoto) -> Photo? {
    guard Self.isValidID(raw.id), let url = Self.url(raw.url, allowedBy: hosts.allowsCatalogFile),
          let credit = Self.words(raw.credit)
    else { return nil }
    return Photo(
      id: raw.id,
      url: url,
      credit: credit,
      pageURL: Self.url(raw.pageUrl?.value, allowedBy: Self.isWebPage),
      licenceURL: Self.url(raw.licenceUrl?.value, allowedBy: Self.isWebPage),
      changes: Self.words(raw.changes?.value),
      pictured: Self.words(raw.pictured?.value),
      takenMonth: (raw.takenMonth?.value).flatMap { try? Date("\($0)-01T00:00:00Z", strategy: .iso8601) }
    )
  }

  private static func isWebPage(_ url: URL) -> Bool {
    url.scheme?.lowercased() == "https" && url.host?.isEmpty == false && url.user() == nil && url.password() == nil
  }

  private static func words(_ text: String?) -> String? {
    let line = text?.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    return line?.isEmpty == false ? line.map(capped) : nil
  }
}
