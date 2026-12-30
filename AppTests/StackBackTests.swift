import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

/// The stack takes a page off by itself when no view hears the Back, and the app has to follow.
@MainActor
final class StackBackTests: XCTestCase {
  private typealias Feed = ManifestFeed

  func testABackThatOnlyTheStackAnswersLeadsWhereThePageLeadsAndClosesWhatItLeft() async throws {
    let fixture = try await AppFixture.inTheList(test: self)
    fixture.model.handle(.search)
    fixture.model.searchText = "old"
    fixture.model.handle(.watch(.recorded, WatchOptions()))

    fixture.model.stackChanged(to: Array(fixture.model.path.dropLast()))
    XCTAssertEqual(fixture.model.screen.name, "search")
    XCTAssertEqual(fixture.model.searchText, "old")
    XCTAssertTrue(fixture.bin.players[0].isClosed, "the player stayed open")

    fixture.model.stackChanged(to: Array(fixture.model.path.dropLast()))
    XCTAssertEqual(fixture.model.screen.name, "gallery")
    XCTAssertEqual(fixture.model.searchText, "", "the typed text was kept")
  }

  func testAPopOfMultiviewWithItsControlsOpenLeavesItAndABackPressOnlyClosesThem() async throws {
    let fixture = try await AppFixture.inASplit(ofRecordings: 2, test: self)
    fixture.model.multiview?.downPressed(on: "old1")
    fixture.model.backPressed()
    XCTAssertEqual(fixture.model.screen.name, "multiview")
    XCTAssertEqual(fixture.model.multiview?.controls.isOpen, false)

    fixture.model.multiview?.downPressed(on: "old1")
    fixture.model.stackChanged(to: [])
    XCTAssertEqual(fixture.model.screen.name, "gallery", "the stack and the app show different pages")
  }

  func testALateFreshListDoesNotOpenTheLivestreamAgainOverAViewerWhoWentBack() async throws {
    let live = Feed.data([Feed.live("now")], generatedAt: "2026-12-23T19:59:00Z")
    let fixture = try AppFixture(saved: live, test: self)
    fixture.model.start()
    let playing = await waitUntil { fixture.model.screen.name == "player" }
    XCTAssertTrue(playing, "the saved list did not open the livestream")

    fixture.model.stackChanged(to: [])
    fixture.serve(Feed.data([Feed.live("now")]))
    await fixture.refreshCatalog()
    await settle()

    XCTAssertEqual(fixture.model.screen.name, "gallery")
  }
}
