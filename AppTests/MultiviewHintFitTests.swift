import AdAstraCore
@testable import AdAstraTV
import SwiftUI
import XCTest

@MainActor
final class MultiviewHintFitTests: XCTestCase {
  private let sizes: [DynamicTypeSize] = [.large, .xxxLarge, .accessibility3, .accessibility5]

  private func width(at size: DynamicTypeSize) -> CGFloat {
    let host = UIHostingController(rootView: ControlsHintLabel().dynamicTypeSize(size))
    return host.sizeThatFits(in: CGSize(width: 2000, height: 400)).width
  }

  func testTheHintFitsBetweenTheLowerTitlesOfFourAtEveryTextSizeWithAndWithoutAClock() {
    let room = TileLayout.hint(forPictures: 4).width
    let withClock = TileLayout.hint(forPictures: 4, clockOn: true).width
    for size in sizes {
      let measured = width(at: size)
      XCTContext.runActivity(named: "hint width at \(size): \(measured) of \(room), \(withClock) with a clock") { _ in }
      XCTAssertLessThanOrEqual(measured, room, "\(size) is \(measured) wide, \(room) fit")
      XCTAssertLessThanOrEqual(measured, withClock, "\(size) with a clock")
    }
  }
}
