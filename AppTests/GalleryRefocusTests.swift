import AdAstraCore
@testable import AdAstraTV
import XCTest

@MainActor
final class GalleryRefocusTests: XCTestCase {
  private let row = (1 ... 12).map { MultiviewVideos.video("s\($0)", minutesAgo: Double($0) * 100, live: false) }

  func testTheStillThatLastHadFocusKeepsItWhenTheRowStillHoldsIt() {
    XCTAssertEqual(GalleryScreen.refocus(on: "s10", in: row, fallback: .video("s1")), .video("s10"))
  }

  func testAStillThatLeftTheRowGivesFocusToTheStartingStill() {
    XCTAssertEqual(GalleryScreen.refocus(on: "gone", in: row, fallback: .video("s1")), .video("s1"))
  }

  func testWithNoStillFocusedYetFocusGoesToTheStartingStill() {
    XCTAssertEqual(GalleryScreen.refocus(on: nil, in: row, fallback: .video("s1")), .video("s1"))
  }
}
