@testable import AdAstraCore
import XCTest

final class MomentFitTests: XCTestCase {
  private func fit(name: Double, event: Double = 150, room: Double, largest: Bool = false) -> MomentFit {
    TogetherRules.momentFit(name: name, event: event, room: room, gap: 12, largestText: largest)
  }

  func testAtFourPicturesWideTheNameAndTheEventBothShow() {
    XCTAssertEqual(fit(name: 260, room: 720), .whole)
  }

  func testWhereBothDoNotFitTheNameIsCutAndTheEventStays() {
    XCTAssertEqual(fit(name: 400, room: 520), .cutName(to: 358))
  }

  func testWhereTheNameCannotKeep200WithTheEventTheEventLeaves() {
    XCTAssertEqual(fit(name: 400, room: 360), .nameOnly)
    XCTAssertEqual(fit(name: 260, room: 300), .nameOnly)
  }

  func testTheNameKeepsExactly200BeforeTheEventLeaves() {
    XCTAssertEqual(fit(name: 400, room: 362), .cutName(to: 200))
    XCTAssertEqual(fit(name: 400, room: 361), .nameOnly)
  }

  func testANameShorterThan200NeedsOnlyItsOwnWidth() {
    XCTAssertEqual(fit(name: 120, room: 282), .whole)
    XCTAssertEqual(fit(name: 120, room: 281), .nameOnly)
  }

  func testAtTheLargestTextOnlyTheNameShowsEvenWhereEverythingFits() {
    XCTAssertEqual(fit(name: 100, room: 720, largest: true), .nameOnly)
  }
}
