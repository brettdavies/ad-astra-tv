@testable import AdAstraCore
import XCTest

final class TogetherChoicesTests: XCTestCase {
  private func choices(_ ids: String...) -> TogetherChoices {
    var made = TogetherChoices()
    for id in ids { made.press(id) }
    return made
  }

  func testIDsKeepTheOrderTheyWereChosenIn() {
    let made = choices("b", "a", "c")
    XCTAssertEqual(made.ids, ["b", "a", "c"])
    XCTAssertEqual(made.first, "b")
  }

  func testNothingChosenHasNoFirst() {
    XCTAssertNil(TogetherChoices().first)
  }

  func testAPressChoosesAndSaysSo() {
    var made = TogetherChoices()
    XCTAssertEqual(made.press("a"), .chosen)
  }

  func testASecondPressTakesItOut() {
    var made = choices("a", "b")
    XCTAssertEqual(made.press("a"), .removed)
    XCTAssertEqual(made.ids, ["b"])
  }

  func testAFifthChangesNothingAndSaysSo() {
    var made = choices("a", "b", "c", "d")
    XCTAssertEqual(made.press("e"), .full)
    XCTAssertEqual(made.ids, ["a", "b", "c", "d"])
  }

  func testAPressOnAChosenOneAtFourTakesItOut() {
    var made = choices("a", "b", "c", "d")
    XCTAssertEqual(made.press("c"), .removed)
    XCTAssertEqual(made.ids, ["a", "b", "d"])
  }

  func testTakingOutTheFirstMakesTheNextOneFirst() {
    var made = choices("a", "b", "c")
    made.press("a")
    XCTAssertEqual(made.first, "b")
    XCTAssertEqual(made.ids, ["b", "c"])
  }

  func testAnIDThatLeftTheCatalogLeavesAndTheRestKeepTheirOrder() {
    var made = choices("c", "gone", "a", "b")
    made.drop(missingFrom: NarrowingBuilder.catalog([TogetherBuilder.video("a"), TogetherBuilder.video("b"), TogetherBuilder.video("c")]))
    XCTAssertEqual(made.ids, ["c", "a", "b"])
  }

  func testStartingWithIDsKeepsAtMostFourWithoutRepeats() {
    XCTAssertEqual(TogetherChoices(["a", "b", "a", "c", "d", "e"]).ids, ["a", "b", "c", "d"])
  }

  func testTheLimitsAreTwoAndFour() {
    XCTAssertEqual(TogetherChoices.minimum, 2)
    XCTAssertEqual(TogetherChoices.limit, 4)
  }
}
