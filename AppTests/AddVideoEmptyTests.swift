import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class AddVideoEmptyTests: XCTestCase {
  private let bothOff = VideoFilters(showsBroadcasts: false, showsVideos: false)
  private let words = "Nothing to add. Broadcasts and Videos are off."

  private func opened(
    _ filters: VideoFilters, live: [Video] = [], together: Bool = false, open: Bool = true
  ) async throws -> MultiviewModel {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b], liveInCatalog: live, test: self)
    rig.model.services.preferences.filters = filters
    if together { await rig.turnOn() }
    if open { rig.model.openControls(.first) }
    return rig.model
  }

  func testWithBothKindsOffAndNothingToAddTheRowSaysSo() async throws {
    let multiview = try await opened(bothOff)

    XCTAssertTrue(multiview.controls.row.isEmpty)
    XCTAssertEqual(AddVideoRow.emptyWords(in: multiview), words)
  }

  func testSomethingLiveKeepsTheRowAndSaysNothing() async throws {
    let live = MultiviewVideos.video("v9", minutesAgo: 1)

    let multiview = try await opened(bothOff, live: [live])

    XCTAssertEqual(multiview.controls.row.map(\.id), ["v9"])
    XCTAssertNil(AddVideoRow.emptyWords(in: multiview))
  }

  func testWithOneKindOnAnEmptyRowStaysAsItIs() async throws {
    for filters in [VideoFilters(showsBroadcasts: true, showsVideos: false), VideoFilters(showsBroadcasts: false, showsVideos: true)] {
      let multiview = try await opened(filters)
      XCTAssertTrue(multiview.controls.row.isEmpty)
      XCTAssertNil(AddVideoRow.emptyWords(in: multiview), "\(filters)")
    }
  }

  func testWithBothKindsOnAnEmptyRowStaysAsItIs() async throws {
    let multiview = try await opened(VideoFilters())

    XCTAssertTrue(multiview.controls.row.isEmpty)
    XCTAssertNil(AddVideoRow.emptyWords(in: multiview))
  }

  func testWithTheModeOnAnEmptyRowStaysAsItIs() async throws {
    let multiview = try await opened(bothOff, together: true)

    XCTAssertTrue(multiview.together.isOn)
    XCTAssertTrue(multiview.controls.row.isEmpty)
    XCTAssertNil(AddVideoRow.emptyWords(in: multiview))
  }

  func testClosedControlsSayNothing() async throws {
    let multiview = try await opened(bothOff, open: false)

    XCTAssertFalse(multiview.controls.isOpen)
    XCTAssertNil(AddVideoRow.emptyWords(in: multiview))
  }

  func testTheWordsGoWhenAKindIsTurnedOn() async throws {
    let multiview = try await opened(bothOff)
    XCTAssertNotNil(AddVideoRow.emptyWords(in: multiview))

    multiview.services.preferences.filters = VideoFilters(showsBroadcasts: true, showsVideos: false)

    XCTAssertNil(AddVideoRow.emptyWords(in: multiview))
  }
}
