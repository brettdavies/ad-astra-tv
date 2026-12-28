@testable import AdAstraCore
import XCTest

final class PhotoDecodingTests: XCTestCase {
  private typealias Build = ManifestBuilder

  private func decode(_ photos: [Any]) throws -> [Photo] {
    try CatalogDecoder(hosts: Build.hosts()).decodePhotos(PhotoBuilder.file(photos))
  }

  func testABadPhotoIsDroppedAndTheRestStay() throws {
    let photos = try decode([
      PhotoBuilder.photo("a"),
      PhotoBuilder.photo("elsewhere", ["url": "https://other.example/v1/photos/b.jpg"]),
      PhotoBuilder.photo("no-credit", ["credit": " "]),
      ["id": "no-address"],
      7,
      PhotoBuilder.photo("c"),
    ])
    XCTAssertEqual(photos.map(\.id), ["a", "c"])
  }

  func testAListWithNoUsablePhotoIsRefusedAndAnEmptyOneIsNot() throws {
    XCTAssertThrowsError(try decode([PhotoBuilder.photo("a", ["credit": " "])]))
    XCTAssertEqual(try decode([]).count, 0)
  }

  func testAPageAddressThatHidesItsHostIsLeftOutAndLongWordsAreCut() throws {
    let photo = try XCTUnwrap(decode([
      PhotoBuilder.photo("a", ["pageUrl": "https://known.example@other.example/x", "credit": String(repeating: "a", count: 5000)]),
    ]).first)
    XCTAssertNil(photo.pageURL)
    XCTAssertEqual(photo.credit.count, CatalogDecoder.maxTitleScalars)
  }

  func testAFieldThatIsMissingOrWrongLeavesThePhotoWithoutIt() throws {
    let photo = try XCTUnwrap(decode([
      PhotoBuilder.photo("a", ["pageUrl": 7, "licenceUrl": "javascript:x", "changes": NSNull(), "takenMonth": "soon"]),
    ]).first)
    XCTAssertEqual(photo.pictured, "Crew-9 Mission")
    XCTAssertNil(photo.pageURL)
    XCTAssertNil(photo.licenceURL)
    XCTAssertNil(photo.changes)
    XCTAssertNil(photo.takenMonth)
  }

  func testTheCaptionLeavesOutWhatIsUnknown() throws {
    let photos = try decode([
      PhotoBuilder.photo("both"),
      PhotoBuilder.photo("mission", ["takenMonth": NSNull()]),
      PhotoBuilder.photo("month", ["pictured": NSNull()]),
      PhotoBuilder.photo("none", ["pictured": NSNull(), "takenMonth": NSNull()]),
    ])
    XCTAssertEqual(photos.map(\.caption), ["Crew-9 Mission, September 2024", "Crew-9 Mission", "September 2024", nil])
  }

  func testBadPhotoFieldsNeverHarmTheCatalog() throws {
    let ids = (1 ... 41).map { "p\($0)" }
    let data = Build.manifest(
      launches: [
        ["id": "many", "title": "Many", "photos": [7, "p1"] + ids],
        ["id": "wrong", "title": "Wrong", "photos": "p1"],
      ],
      top: ["photos": "https://other.example/v1/photos.json"]
    )
    let catalog = try CatalogDecoder(hosts: Build.hosts()).decode(data)
    XCTAssertNil(catalog.photoList)
    XCTAssertEqual(catalog.launches.map(\.photoIDs), [["p1"] + ids.prefix(39), []])
  }
}
