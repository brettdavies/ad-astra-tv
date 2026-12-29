import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class LaunchChoiceTests: XCTestCase {
  typealias Feed = ManifestFeed

  private let minutesPerDay = 1440.0

  private func launch(_ id: String, _ rocket: String) -> [String: Any] {
    ["id": id, "title": "Launch \(id)", "rocket": rocket, "landingSite": "drone-ship"]
  }

  /// A link opens Browse Videos only on a clip, so the two that the tests link to are clips.
  private func videos() -> [[String: Any]] {
    let recent = (1 ... 25).map {
      Feed.video("v\($0)", kind: $0 == 25 ? "posted-video" : "broadcast", minutesAgo: Double(60 + $0), launchID: "L\($0)")
    }
    let old = Feed.video("old", kind: "posted-video", minutesAgo: 500 * minutesPerDay, launchID: "L-old")
    return recent + [old]
  }

  private func launches() -> [[String: Any]] {
    (1 ... 25).map { launch("L\($0)", "falcon-9") } + [launch("L-old", "starship")]
  }

  private func openApp() async throws -> AppFixture {
    let fixture = try AppFixture(test: self)
    fixture.model.services.preferences.filters = VideoFilters(showsBroadcasts: true, showsVideos: true)
    fixture.serve(Feed.data(videos(), launches: launches()))
    fixture.model.start()
    let ok = await waitUntil { fixture.catalogIsFresh && fixture.model.screen.name != "opening" }
    XCTAssertTrue(ok)
    fixture.model.handle(.settings)
    return fixture
  }

  private func follow(_ link: String, in fixture: AppFixture) async throws {
    try fixture.model.handle(url: XCTUnwrap(URL(string: link)))
    await settle()
  }

  private func allVideosFocus(_ fixture: AppFixture) -> String? {
    if case .allVideos = fixture.model.screen { fixture.model.returnVideo } else { nil }
  }

  private func video(_ id: String, in fixture: AppFixture) throws -> Video {
    try XCTUnwrap(fixture.catalog.state.catalog?.videos.first { $0.id == id })
  }

  func testTheChoiceSurvivesPlayingAVideoAndComingBack() async throws {
    let fixture = try await openApp()
    try await follow("adastratv://video/v25", in: fixture)
    fixture.model.launchChoice = LaunchChoice(rocket: .falcon9, year: .allYears)
    try fixture.model.handle(.watch(video("v24", in: fixture), WatchOptions()))
    XCTAssertEqual(fixture.model.screen.name, "player")
    fixture.model.handle(.leavePlayer(alert: nil))
    XCTAssertEqual(fixture.model.screen.name, "allVideos")
    XCTAssertEqual(allVideosFocus(fixture), "v24")
    XCTAssertEqual(fixture.model.launchChoice, LaunchChoice(rocket: .falcon9, year: .allYears))
  }

  func testTheChoiceIsGoneAfterTheGallery() async throws {
    let fixture = try await openApp()
    try await follow("adastratv://video/v25", in: fixture)
    fixture.model.launchChoice = LaunchChoice(rocket: .falcon9, site: .droneShip, year: .year(2025))
    fixture.model.handle(.gallery(focus: nil))
    XCTAssertEqual(fixture.model.launchChoice, LaunchChoice())
    fixture.model.handle(.allVideos)
    XCTAssertEqual(fixture.model.launchChoice, LaunchChoice())
  }

  func testALinkToAnOldVideoClearsTheRocketAndShowsThatVideosYear() async throws {
    let fixture = try await openApp()
    try await follow("adastratv://video/v25", in: fixture)
    fixture.model.launchChoice = LaunchChoice(rocket: .falcon9)
    try await follow("adastratv://video/old", in: fixture)
    let year = try Calendar.autoupdatingCurrent.component(.year, from: video("old", in: fixture).date)
    XCTAssertEqual(fixture.model.launchChoice, LaunchChoice(year: .year(year)))
    XCTAssertEqual(allVideosFocus(fixture), "old")
  }

  func testALinkToAVideoInRecentLeavesNoYear() async throws {
    let fixture = try await openApp()
    try await follow("adastratv://video/v25", in: fixture)
    fixture.model.launchChoice = LaunchChoice(rocket: .falcon9, year: .year(2020))
    try await follow("adastratv://video/v25", in: fixture)
    XCTAssertEqual(fixture.model.launchChoice, LaunchChoice())
    XCTAssertEqual(allVideosFocus(fixture), "v25")
  }

  func testAVideoThatIsNotOnTheNarrowedPageKeepsTheChoiceOnTheWayBack() async throws {
    let fixture = try await openApp()
    try await follow("adastratv://video/v25", in: fixture)
    fixture.model.launchChoice = LaunchChoice(rocket: .starship)
    try fixture.model.handle(.watch(video("v3", in: fixture), WatchOptions()))
    fixture.model.handle(.leavePlayer(alert: nil))
    XCTAssertEqual(fixture.model.screen.name, "allVideos")
    XCTAssertEqual(fixture.model.launchChoice, LaunchChoice(rocket: .starship))
  }

  func testALinkToAVideoTheFiltersHideClearsTheChoiceAndNamesNoYear() async throws {
    let fixture = try await openApp()
    try await follow("adastratv://video/v25", in: fixture)
    fixture.model.services.preferences.filters = VideoFilters(showsBroadcasts: true, showsVideos: false)
    fixture.model.launchChoice = LaunchChoice(rocket: .falcon9)
    try await follow("adastratv://video/old", in: fixture)
    XCTAssertEqual(fixture.model.launchChoice, LaunchChoice())
    XCTAssertNil(allVideosFocus(fixture))
  }
}
