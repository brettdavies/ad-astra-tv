import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class WayBackTests: XCTestCase {
  typealias Feed = ManifestFeed

  private let choice = LaunchChoice(rocket: .falconHeavy, year: .allYears)

  private func launches() -> [[String: Any]] {
    (1 ... 25).map { ["id": "L\($0)", "title": "Launch \($0)", "rocket": "falcon-heavy", "landingSite": "drone-ship"] }
  }

  private func catalog(extra: [[String: Any]] = []) -> Data {
    let recent = (1 ... 25).map { Feed.video("v\($0)", minutesAgo: Double(60 + $0), launchID: "L\($0)") }
    return Feed.data(recent + extra, launches: launches())
  }

  private func openApp(extra: [[String: Any]] = []) async throws -> AppFixture {
    let fixture = try AppFixture(test: self)
    fixture.serve(catalog(extra: extra))
    fixture.model.start()
    let ok = await waitUntil { fixture.catalogIsFresh && fixture.model.screen.name != "opening" }
    XCTAssertTrue(ok)
    return fixture
  }

  private func inAllVideos(_ fixture: AppFixture) throws {
    fixture.model.handle(.allVideos)
    fixture.model.launchChoice = choice
    try fixture.model.handle(.watch(video("v24", in: fixture), WatchOptions()))
  }

  private func video(_ id: String, in fixture: AppFixture) throws -> Video {
    try XCTUnwrap(fixture.catalog.state.catalog?.videos.first { $0.id == id })
  }

  private func allVideosFocus(_ fixture: AppFixture) -> String? {
    if case let .allVideos(focus) = fixture.model.screen { focus } else { nil }
  }

  private func galleryFocus(_ fixture: AppFixture) -> GalleryFocus? {
    if case let .gallery(focus) = fixture.model.screen { focus } else { nil }
  }

  private func pageHasChoices(_ rig: TogetherPageRig, _ ids: [String], file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertEqual(rig.model.screen.name, "launchTogether", file: file, line: line)
    XCTAssertEqual(rig.model.together?.choices.ids, ids, "the chosen launches were lost", file: file, line: line)
  }

  private func backFromTheSplit(_ model: AppModel) {
    model.exitPressedOnSplit()
    if model.screen.name == "multiview" { model.exitPressedOnSplit() }
  }

  private func returnToTheApp(_ model: AppModel) async {
    model.scenePhaseChanged(.background)
    model.scenePhaseChanged(.active)
    let done = await waitUntil { !model.isReturning }
    XCTAssertTrue(done, "the return did not finish")
    await settle()
  }

  func testReturningWithNothingLiveToAVideoOpenedFromAllVideosShowsAllVideosOnItWithTheMenusKept() async throws {
    let fixture = try await openApp()
    try inAllVideos(fixture)

    await returnToTheApp(fixture.model)

    XCTAssertEqual(fixture.model.screen.name, "allVideos")
    XCTAssertEqual(allVideosFocus(fixture), "v24")
    XCTAssertEqual(fixture.model.launchChoice, choice)
  }

  func testReturningWithNothingLiveToPicturesStartedOnThePageShowsTheSplitAndBackShowsThePageWithTheThreeChosen() async throws {
    let rig = try TogetherPageRig(test: self)
    try rig.serveFiles()
    let split = try await rig.opened(choosing: ["a", "b", "c"])

    await returnToTheApp(rig.model)

    XCTAssertEqual(rig.model.screen.name, "multiview")
    XCTAssertTrue(rig.model.multiview === split)
    XCTAssertEqual(split.tiles.map(\.id), ["a", "b", "c"])
    backFromTheSplit(rig.model)
    pageHasChoices(rig, ["a", "b", "c"])
    XCTAssertNil(rig.model.multiview)
  }

  func testReturningWithOneLiveWhileThePageShowedPlaysItAndBackShowsThePageWithTheThree() async throws {
    let rig = try TogetherPageRig(live: true, test: self)
    try rig.serveFiles()
    await rig.openPage()
    rig.choose(["a", "b", "c"])

    await returnToTheApp(rig.model)

    guard case let .player(model, _) = rig.model.screen else { return XCTFail("not playing: \(rig.model.screen.name)") }
    XCTAssertEqual(model.video.id, "now")
    rig.model.handle(.leavePlayer(alert: nil))
    pageHasChoices(rig, ["a", "b", "c"])
  }

  func testBackFromASplitOpenedFromAVideoInAllVideosReturnsToAllVideosOnThatVideoWithTheMenusKept() async throws {
    let fixture = try await openApp()
    try inAllVideos(fixture)
    try fixture.model.handle(.multiview(.with(video("v24", in: fixture))))
    XCTAssertEqual(fixture.model.screen.name, "multiview")
    try fixture.model.multiview?.add(video("v23", in: fixture))

    backFromTheSplit(fixture.model)

    XCTAssertEqual(fixture.model.screen.name, "allVideos")
    XCTAssertEqual(allVideosFocus(fixture), "v24")
    XCTAssertEqual(fixture.model.launchChoice, choice)
  }

  func testBackFromASplitWithOnePictureStillReturnsToThePlayer() async throws {
    let fixture = try await openApp()
    try inAllVideos(fixture)
    try fixture.model.handle(.multiview(.with(video("v24", in: fixture))))

    fixture.model.exitPressedOnSplit()

    guard case let .player(model, origin) = fixture.model.screen else { return XCTFail("not on the player") }
    XCTAssertEqual(model.video.id, "v24")
    XCTAssertEqual(origin, .allVideos)
  }

  func testBackFromASplitOpenedWithTheSixthStillReturnsToTheGalleryOnThatStill() async throws {
    let fixture = try await openApp()
    let sixth = try video("v6", in: fixture)
    fixture.model.handle(.multiview(.with(sixth)))
    try fixture.model.multiview?.add(video("v7", in: fixture))

    backFromTheSplit(fixture.model)

    XCTAssertEqual(fixture.model.screen.name, "gallery")
    XCTAssertEqual(galleryFocus(fixture), .video("v6"))
  }

  func testReturningWithNothingLiveToAPictureInFullScreenShowsTheSplitFocusedOnItAndBackShowsTheGallery() async throws {
    let fixture = try await openApp()
    let sixth = try video("v6", in: fixture)
    fixture.model.handle(.multiview(.with(sixth)))
    try fixture.model.multiview?.add(video("v7", in: fixture))
    fixture.model.openTile("v6")
    XCTAssertEqual(fixture.model.screen.name, "player")

    await returnToTheApp(fixture.model)

    XCTAssertEqual(fixture.model.screen.name, "multiview")
    XCTAssertEqual(fixture.model.multiview?.tiles.map(\.id), ["v6", "v7"])
    XCTAssertEqual(fixture.model.multiview?.soundID, "v6")
    XCTAssertEqual(fixture.model.multiview?.focusRequest?.target, .tile("v6"))
    backFromTheSplit(fixture.model)
    XCTAssertEqual(fixture.model.screen.name, "gallery")
    XCTAssertEqual(galleryFocus(fixture), .video("v6"))
    XCTAssertNil(fixture.model.multiview)
  }

  func testWatchLiveOnThePageKeepsTheThreeChosenAndBackShowsThemAgain() async throws {
    let rig = try TogetherPageRig(live: true, test: self)
    try rig.serveFiles()
    await rig.openPage()
    rig.choose(["a", "b", "c"])
    let live = try XCTUnwrap(rig.services.catalog.state.catalog?.videos.first { $0.id == "now" })

    rig.model.handle(.watch(live, WatchOptions()))

    XCTAssertEqual(rig.model.screen.name, "player")
    rig.model.handle(.leavePlayer(alert: nil))
    pageHasChoices(rig, ["a", "b", "c"])
  }

  func testWatchLiveOfTwoOnThePageOpensASplitAndBackShowsThePageWithTheThreeChosen() async throws {
    let rig = try TogetherPageRig(live: true, alsoLive: ["now2"], test: self)
    try rig.serveFiles()
    await rig.openPage()
    rig.choose(["a", "b", "c"])
    let live = try XCTUnwrap(rig.services.catalog.state.catalog.map { OpeningRules.liveVideos(in: $0, now: rig.services.time.now) })
    let request = try XCTUnwrap(AppRequest.watchLive(live))

    rig.model.handle(request)

    XCTAssertEqual(rig.model.screen.name, "multiview")
    backFromTheSplit(rig.model)
    pageHasChoices(rig, ["a", "b", "c"])
  }

  func testBackThroughTheListOpenedFromAVideoOnThePageReachesThatVideoAtItsPlace() async throws {
    let rig = try TogetherPageRig(live: true, test: self)
    try rig.serveFiles()
    await rig.openPage()
    rig.model.handle(.gallery(focus: nil))
    let old = try XCTUnwrap(rig.services.catalog.state.catalog?.videos.first { $0.id == "a" })
    rig.model.handle(.watch(old, WatchOptions()))
    rig.model.handle(.launchTogetherWith(old))
    pageHasChoices(rig, ["a"])
    let live = try XCTUnwrap(rig.services.catalog.state.catalog?.videos.first { $0.id == "now" })
    rig.model.handle(.watch(live, WatchOptions()))
    XCTAssertEqual(rig.model.screen.name, "player")

    rig.model.handle(.leavePlayer(alert: nil))
    pageHasChoices(rig, ["a"])
    rig.model.leaveTogetherPage()

    guard case let .player(model, _) = rig.model.screen else { return XCTFail("not on the video: \(rig.model.screen.name)") }
    XCTAssertEqual(model.video.id, "a")
  }

  func testTheListOpenedFromALiveVideoOnThePageDoesNotLoopBack() async throws {
    let rig = try TogetherPageRig(live: true, test: self)
    try rig.serveFiles()
    await rig.openPage()
    rig.choose(["b"])
    let live = try XCTUnwrap(rig.services.catalog.state.catalog?.videos.first { $0.id == "now" })
    rig.model.handle(.watch(live, WatchOptions()))
    let old = try XCTUnwrap(rig.services.catalog.state.catalog?.videos.first { $0.id == "a" })
    rig.model.handle(.watch(old, WatchOptions()))

    rig.model.handle(.launchTogetherWith(old))

    pageHasChoices(rig, ["b", "a"])
    rig.model.leaveTogetherPage()
    XCTAssertEqual(rig.model.screen.name, "gallery", "a Back from the page did not leave it")
  }
}
