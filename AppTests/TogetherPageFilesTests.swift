import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class TogetherPageFilesTests: XCTestCase {
  private func makeRig() throws -> TogetherPageRig {
    let rig = try TogetherPageRig(test: self)
    try rig.serveFiles()
    return rig
  }

  private func asked(_ rig: TogetherPageRig) -> Set<String> {
    Set(rig.fixture.fetcher.requests.compactMap { url in
      rig.ids.first { TogetherPageRig.address($0) == url }
    })
  }

  private func read(_ rig: TogetherPageRig) -> Set<String> {
    Set(rig.ids.filter { rig.services.launches.launchFile("launch-\($0)") != nil })
  }

  func testOnlyTheLaunchFilesStartWouldPlayAreAskedFor() async throws {
    let rig = try makeRig()
    await rig.openPage()
    await rig.sync()
    XCTAssertEqual(asked(rig), ["a", "b"], "with nothing chosen Start plays the ready-made pair")

    rig.choose(["c"])
    await rig.sync()
    XCTAssertEqual(read(rig), [], "one chosen launch plays nothing, so no file stays held")

    rig.choose(["d"])
    await rig.sync()
    XCTAssertEqual(read(rig), ["c", "d"])
    XCTAssertEqual(asked(rig), ["a", "b", "c", "d"])
    XCTAssertFalse(rig.fixture.fetcher.requests.isEmpty)
  }

  func testNoneOfTheWholePagesFilesAreAskedFor() async throws {
    let rig = try makeRig()
    await rig.openPage()
    rig.choose(["a", "b"])
    await rig.sync()

    XCTAssertEqual(asked(rig), ["a", "b"], "the whole page's files were asked for")
    XCTAssertEqual(read(rig), ["a", "b"])
  }

  func testLeavingThePageReleasesEveryFile() async throws {
    let rig = try makeRig()
    await rig.openPage()
    rig.choose(["a", "b", "c"])
    await rig.sync()
    XCTAssertEqual(read(rig), ["a", "b", "c"])

    rig.model.handle(.gallery(focus: nil))

    XCTAssertNil(rig.model.together)
    XCTAssertEqual(read(rig), [])
  }

  func testStoppingTheAppReleasesEveryFile() async throws {
    let rig = try makeRig()
    await rig.openPage()
    await rig.sync()
    XCTAssertEqual(read(rig), ["a", "b"])

    rig.model.stop()

    XCTAssertNil(rig.model.together)
    XCTAssertEqual(read(rig), [])
  }

  func testTheFilesStayWhileThePicturesItStartedAreShown() async throws {
    let rig = try makeRig()
    await rig.openPage()
    rig.choose(["a", "b"])
    await rig.sync()
    let multiview = try await rig.start()
    XCTAssertNotNil(rig.model.together)
    XCTAssertEqual(read(rig), ["a", "b"])

    rig.model.openTile("a")
    XCTAssertNotNil(rig.model.together, "the full-screen player dropped the page")
    rig.model.returnToMultiview()
    XCTAssertTrue(rig.model.multiview === multiview)
    XCTAssertEqual(read(rig), ["a", "b"])
  }

  func testAnyOtherScreenDropsTheModelAndTheFiles() async throws {
    for leave in [AppRequest.allVideos, .settings, .gallery(focus: nil)] {
      let rig = try makeRig()
      await rig.openPage()
      rig.choose(["a", "b"])
      await rig.sync()

      rig.model.handle(leave)

      XCTAssertNil(rig.model.together, "\(leave)")
      XCTAssertEqual(read(rig), [], "\(leave)")
    }
  }

  func testWatchLiveFromThePageKeepsTheModelAndTheFilesWhileItPlaysAndDropsThemAtTheList() async throws {
    let rig = try TogetherPageRig(live: true, test: self)
    try rig.serveFiles()
    await rig.openPage()
    rig.choose(["a", "b"])
    await rig.sync()
    let live = try XCTUnwrap(rig.services.catalog.state.catalog?.videos.first { $0.id == "now" })

    rig.model.handle(.watch(live, WatchOptions()))

    XCTAssertEqual(rig.model.screen.name, "player")
    XCTAssertNotNil(rig.model.together, "the live player dropped the page")
    XCTAssertEqual(read(rig), ["a", "b"])

    rig.model.handle(.leavePlayer(alert: nil))
    XCTAssertEqual(rig.model.screen.name, "launchTogether")
    rig.model.handle(.gallery(focus: nil))

    XCTAssertNil(rig.model.together)
    XCTAssertEqual(read(rig), [])
  }
}
