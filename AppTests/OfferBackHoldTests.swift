@testable import AdAstraTV
import XCTest

@MainActor
final class OfferBackHoldTests: XCTestCase {
  func testBackJustAfterAnOfferClosesByItselfIsIgnoredButNotAfterTheViewerClosesIt() async throws {
    let timedOut = try await StartOfferRig.make(test: self)
    await timedOut.playing()
    await timedOut.tick()
    XCTAssertFalse(timedOut.contextual.isEmpty, "no offer")
    for _ in 0 ..< 12 where !timedOut.contextual.isEmpty { await timedOut.tick() }
    XCTAssertTrue(timedOut.contextual.isEmpty, "the offer stayed")

    timedOut.model.backPressed()
    XCTAssertEqual(timedOut.fixture.requests.leaves, 0, "a Back on its way to the offer left the video")
    await timedOut.time.advanceAndWait(by: 1)
    timedOut.model.backPressed()
    XCTAssertEqual(timedOut.fixture.requests.leaves, 1, "a Back a second later did not leave")

    let closed = try await StartOfferRig.make(test: self)
    await closed.playing()
    await closed.tick()
    try await closed.press("Keep Watching")
    closed.model.backPressed()
    XCTAssertEqual(closed.fixture.requests.leaves, 1, "Back was held after the viewer closed the offer")

    let backedOut = try await StartOfferRig.make(test: self)
    await backedOut.playing()
    await backedOut.tick()
    backedOut.model.backPressed()
    backedOut.model.backPressed()
    XCTAssertEqual(backedOut.fixture.requests.leaves, 1, "Back was held after Back closed the offer")
  }
}
