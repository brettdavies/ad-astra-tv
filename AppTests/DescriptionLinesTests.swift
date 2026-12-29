import AdAstraCore
@testable import AdAstraTV
import SwiftUI
import XCTest

@MainActor
final class DescriptionLinesTests: XCTestCase {
  private func height(_ description: String?) -> CGFloat {
    let video = description.map {
      Video(id: "v", kind: .broadcast, title: "Title", description: $0, date: Date(timeIntervalSince1970: 0))
    }
    let line = FocusedVideoLine(video: video).dynamicTypeSize(.large)
    return UIHostingController(rootView: line).sizeThatFits(in: CGSize(width: 1740, height: 1080)).height
  }

  func testThePlaceForTheDescriptionIsTwoLinesHighWhateverItHolds() {
    let longest = Array(repeating: "satellites", count: 40).joined(separator: " ")
    XCTAssertGreaterThan(height(nil), 60, "two lines of 25-point text")
    XCTAssertEqual(height(longest), height(nil), accuracy: 1)
    XCTAssertEqual(height("Short."), height(nil), accuracy: 1)
  }
}
