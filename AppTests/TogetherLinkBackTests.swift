import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class TogetherLinkBackTests: XCTestCase {
  private let link = URL(string: "adastratv://together/a/b")!

  private func opened(over id: String? = nil) async throws -> (WatchTogetherRig, MultiviewModel) {
    let rig = try WatchTogetherRig(test: self)
    await rig.start()
    if let id { try await rig.watch(id) }
    rig.model.handle(url: link)
    let up = await waitUntil { rig.model.multiview?.tiles.count == 2 }
    XCTAssertTrue(up, "the two pictures did not open")
    return try (rig, XCTUnwrap(rig.model.multiview))
  }

  private func assertOnThePage(_ rig: WatchTogetherRig, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertEqual(rig.model.screen.name, "launchTogether", file: file, line: line)
    XCTAssertNil(rig.model.multiview, file: file, line: line)
    XCTAssertEqual(rig.model.together?.choices.ids, ["a", "b"], "the two were not chosen", file: file, line: line)
    XCTAssertTrue(rig.model.together?.hasStarted ?? false, file: file, line: line)
  }

  func testTheLinkPlaysTheTwoPicturesAtOnceAndDoesNotOpenThePage() async throws {
    let (rig, multiview) = try await opened()

    XCTAssertEqual(rig.model.screen.name, "multiview")
    XCTAssertEqual(multiview.tiles.map(\.id), ["a", "b"])
    XCTAssertFalse(multiview.holdsStart, "the pictures are held, so the link no longer plays at once")
  }

  func testBackFromTheLinkedPicturesGoesToThePageWithTheTwoChosen() async throws {
    let (rig, _) = try await opened()

    rig.model.exitPressedOnSplit()

    assertOnThePage(rig)
  }

  func testBackFromThatPageGoesToTheGallery() async throws {
    let (rig, _) = try await opened()
    rig.model.exitPressedOnSplit()

    rig.model.leaveTogetherPage()

    XCTAssertEqual(rig.model.screen.name, "gallery")
    XCTAssertNil(rig.model.together)
  }

  func testWithOnePictureLeftBackGoesToThePageEvenWhenTheLinkCameOverAPlayer() async throws {
    let (rig, multiview) = try await opened(over: "c")
    multiview.perform(.remove)
    XCTAssertEqual(multiview.tiles.count, 1)

    rig.model.exitPressedOnSplit()

    assertOnThePage(rig)
  }

  func testALinkAskedOnThePageReplacesItsChoices() async throws {
    let rig = try WatchTogetherRig(test: self)
    await rig.start()
    rig.model.handle(.launchTogether)
    rig.model.together?.press("c")

    rig.model.handle(url: link)
    let up = await waitUntil { rig.model.multiview?.tiles.count == 2 }
    XCTAssertTrue(up)
    rig.model.exitPressedOnSplit()

    assertOnThePage(rig)
  }
}
