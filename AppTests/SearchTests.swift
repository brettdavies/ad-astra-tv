import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import SwiftUI
import XCTest

@MainActor
final class SearchTests: XCTestCase {
  typealias Feed = ManifestFeed

  private func inTheList() async throws -> AppFixture {
    let fixture = try AppFixture(test: self)
    fixture.serve(
      Feed.data([
        Feed.video("recent", minutesAgo: 60), Feed.video("clip", kind: "posted-video", minutesAgo: 120),
        Feed.video("ancient", minutesAgo: 60 * 24 * 900),
      ])
    )
    fixture.model.services.preferences.filters = .firstChoice
    fixture.model.start()
    let ok = await waitUntil { fixture.model.screen.name == "gallery" }
    XCTAssertTrue(ok)
    return fixture
  }

  private func video(_ id: String, in fixture: AppFixture) throws -> Video {
    try XCTUnwrap(fixture.catalog.state.catalog?.videos.first { $0.id == id })
  }

  func testAPostedVideoAndAnOldOneAreFoundWithBroadcastsOnlyChosen() async throws {
    let fixture = try await inTheList()
    let services = fixture.model.services
    let now = services.time.now
    XCTAssertEqual(services.launchPage(LaunchChoice(), at: now, calendar: .current).videos.map(\.id), ["recent"])
    let search = VideoSearch(videos: SearchScreen.videos(in: services, now: now))
    XCTAssertEqual(search.results(for: "clip")?.map(\.id), ["clip"])
    XCTAssertEqual(search.results(for: "ancient")?.map(\.id), ["ancient"])
  }

  func testAVideoPlayedFromHereReturnsToItWithTheTextKept() async throws {
    let fixture = try await inTheList()
    fixture.model.handle(.search)
    fixture.model.searchText = "clip"
    try fixture.model.handle(.watch(video("clip", in: fixture), WatchOptions()))
    XCTAssertEqual(fixture.model.trail, ["search", "player"])
    fixture.model.handle(.leavePlayer(alert: nil))
    XCTAssertEqual(fixture.model.returnVideo, "clip")
    XCTAssertEqual(fixture.model.searchText, "clip")
  }

  func testASplitOpenedFromHereReturnsToTheVideoItOpenedWithAndTheTextKept() async throws {
    let fixture = try await inTheList()
    fixture.model.handle(.search)
    fixture.model.searchText = "recent"
    try fixture.model.handle(.multiview(.with(video("recent", in: fixture))))
    XCTAssertEqual(fixture.model.screen.name, "multiview")
    fixture.model.leaveSplit()
    XCTAssertEqual(fixture.model.returnVideo, "recent")
    XCTAssertEqual(fixture.model.searchText, "recent")
  }

  func testLeavingGoesToTheGalleryButtonOrToBrowseVideosEvenAfterAVideo() async throws {
    let fixture = try await inTheList()
    fixture.model.handle(.search)
    fixture.model.goBack()
    XCTAssertEqual(fixture.model.screen.name, "gallery")
    XCTAssertNil(fixture.model.returnFocus, "the stack gives the button focus back")

    fixture.model.show(.allVideos)
    fixture.model.handle(.search)
    try fixture.model.handle(.watch(video("recent", in: fixture), WatchOptions()))
    fixture.model.handle(.leavePlayer(alert: nil))
    fixture.model.goBack()
    XCTAssertEqual(fixture.model.trail, ["allVideos"])
  }

  func testBackFromAVideoAfterTheHomeScreenReturnsToItOnThisScreenWithTheTextKept() async throws {
    let fixture = try await inTheList()
    fixture.model.handle(.search)
    fixture.model.searchText = "recent"
    try fixture.model.handle(.watch(video("recent", in: fixture), WatchOptions()))
    await fixture.awayAndBack()
    fixture.model.handle(.leavePlayer(alert: nil))
    XCTAssertEqual(fixture.model.returnVideo, "recent")
    XCTAssertEqual(fixture.model.searchText, "recent")
  }

  func testTheTextIsEmptyOnceNoWayBackLeadsToThePage() async throws {
    let fixture = try await inTheList()
    for leave in [{ $0.goBack() }, { $0.handle(.gallery(focus: nil)) }] as [(AppModel) -> Void] {
      fixture.model.handle(.search)
      fixture.model.searchText = "recent"
      leave(fixture.model)
      XCTAssertEqual(fixture.model.searchText, "")
    }
  }

  func testTheChoicesOnAllVideosSurviveAVisit() async throws {
    let fixture = try await inTheList()
    fixture.model.show(.allVideos)
    fixture.model.launchChoice = LaunchChoice(rocket: .falcon9, site: .droneShip)
    fixture.model.handle(.search)
    fixture.model.goBack()
    XCTAssertEqual(fixture.model.screen.name, "allVideos")
    XCTAssertEqual(fixture.model.launchChoice, LaunchChoice(rocket: .falcon9, site: .droneShip))
  }

  func testColumnsFollowTheWidthTheGridReallyGetsAndTheTextSize() {
    XCTAssertEqual(SearchContent.columnCount(for: .large, width: 1760), 4)
    XCTAssertEqual(SearchContent.columnCount(for: .large, width: 1300), 2)
    XCTAssertEqual(SearchContent.columnCount(for: .large, width: 400), 1)
    XCTAssertEqual(SearchContent.columnCount(for: .accessibility5, width: 1760), 3)
    XCTAssertEqual(SearchContent.columnCount(for: .large, width: 0), 4, "an unmeasured width must keep the usual columns")
  }

  func testResultsThatAreThereAtOnceStillTakeOnlyTheRoomBesideTheKeyboard() async throws {
    let fixture = try await inTheList()
    let videos = SearchScreen.videos(in: fixture.model.services, now: fixture.model.services.time.now)
    let measured = MeasuredWidth()
    let window = try UIWindow(windowScene: XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene))
    window.rootViewController = UIHostingController(rootView: ResultsBesideTheKeyboard(videos: videos, measured: measured))
    window.isHidden = false
    addTeardownBlock { @MainActor in window.isHidden = true }

    let fits = await waitUntil { measured.width == ResultsBesideTheKeyboard.room }
    XCTAssertTrue(fits, "the results took \(measured.width) points of \(ResultsBesideTheKeyboard.room)")
  }

  func testTheCountReadsOneVideoOrManyVideos() {
    XCTAssertEqual(SearchContent.countLine(1), "1 video")
    XCTAssertEqual(SearchContent.countLine(12), "12 videos")
  }

  func testTheTypedTextIsNowhereInTheSavedDefaults() async throws {
    let fixture = try await inTheList()
    let suite = "SearchTests.\(UUID().uuidString)"
    let own = try XCTUnwrap(UserDefaults(suiteName: suite))
    addTeardownBlock { own.removePersistentDomain(forName: suite) }
    let services = fixture.model.services
    let model = AppModel(services: AppServices(
      time: services.time, fetcher: services.fetcher, reachability: services.reachability,
      makePlayer: services.makePlayer, catalog: services.catalog, savedPlaces: SavedPlaces(defaults: own),
      preferences: Preferences(defaults: own), launches: services.launches
    ))
    addTeardownBlock { @MainActor in model.stop() }
    model.handle(.search)
    model.searchText = "zqxjv wavelength"
    try model.handle(.watch(video("recent", in: fixture), WatchOptions()))
    model.handle(.leavePlayer(alert: nil))
    for store in [own, UserDefaults.standard] {
      let saved = store.dictionaryRepresentation()
      XCTAssertFalse(saved.contains { "\($0.key) \($0.value)".contains("zqxjv") }, "the text reached the saved settings")
    }
  }
}

@MainActor
private final class MeasuredWidth {
  var width: CGFloat = 0
}

private struct ResultsBesideTheKeyboard: View {
  static let room: CGFloat = 1250

  let videos: [Video]
  let measured: MeasuredWidth
  @State private var width: CGFloat = 0
  @State private var position = ScrollPosition()
  @FocusState private var focused: String?

  var body: some View {
    SearchContent(
      results: videos, described: nil, notice: nil, columns: SearchContent.columnCount(for: .large, width: width),
      now: Date(), calendar: .current, places: nil, returnTarget: nil, focus: $focused, position: $position,
      gridWidth: $width, onSelect: { _ in }, onNoticeButton: { _ in }
    )
    .frame(width: Self.room)
    .onChange(of: width) { measured.width = width }
  }
}
