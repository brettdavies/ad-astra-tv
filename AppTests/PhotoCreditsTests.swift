import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class PhotoCreditsTests: XCTestCase {
  private func photo(_ id: String, licence: String? = nil, changes: String? = nil, pictured: String? = nil) throws -> Photo {
    try Photo(
      id: id, url: XCTUnwrap(URL(string: "https://data.example/\(id).jpg")), credit: "Photo: A. Tester",
      pageURL: URL(string: "https://pictures.example/File:Crew%E2%80%99s_Pad_(1).jpg"),
      licenceURL: licence.flatMap(URL.init(string:)), changes: changes, pictured: pictured
    )
  }

  func testARowNamesTheMissionThenTheCreditTheChangeAndItsLinksAsPlainText() throws {
    let row = try PhotoCredits.row(
      photo("a", licence: "https://licences.example/by/2.0", changes: "sky extended", pictured: "Crew-9 Mission")
    )
    XCTAssertEqual(row, """
    ## Crew-9 Mission
    Photo: A. Tester
    Sky extended
    pictures.example/File:Crew’s_Pad_(1).jpg
    licences.example/by/2.0
    """)
  }

  func testAPhotoOfNoKnownMissionStartsWithItsCredit() throws {
    XCTAssertTrue(try PhotoCredits.row(photo("a")).hasPrefix("## Photo: A. Tester\n"))
  }

  func testTheAppsOwnPhotoShipsInTheAppAndIsCreditedOnceWithOrWithoutAList() throws {
    XCTAssertNotNil(UIImage(contentsOfFile: SettingsPicture.photo.url.path))
    let own = PhotoCredits.row(SettingsPicture.photo)
    let without = PhotoCredits.page([], isMissing: true)
    XCTAssertTrue(without.contains(own))
    XCTAssertTrue(without.contains(TroubleRules.couldNotCheck))
    let with = try PhotoCredits.page([photo("a"), SettingsPicture.photo], isMissing: false)
    XCTAssertEqual(with.components(separatedBy: own).count, 2)
    XCTAssertFalse(with.contains(TroubleRules.couldNotCheck))
  }

  func testThePageSaysThatItCouldNotCheckWhenTheCatalogItselfCannotBeReadAgain() async throws {
    let fixture = try await AppFixture.inTheList(test: self)
    XCTAssertFalse(PhotoCredits.page(in: fixture.catalog).contains(TroubleRules.couldNotCheck))

    fixture.fetcher.reply(.failure(FetchError.badStatus(500)))
    await fixture.catalog.readPhotosAgain()
    XCTAssertTrue(PhotoCredits.page(in: fixture.catalog).contains(TroubleRules.couldNotCheck))
  }

  func testAPageShowsWordsThatArriveWhileItIsOpen() {
    let view = PolicyTextView(start: 0)
    view.show("# One", size: 29, titleSize: 76)
    view.show("# One\n\nTwo", size: 29, titleSize: 76)
    XCTAssertEqual(view.text, "One\nTwo")
  }
}
