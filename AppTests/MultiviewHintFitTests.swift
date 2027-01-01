import AdAstraCore
@testable import AdAstraTV
import SwiftUI
import XCTest

@MainActor
final class MultiviewHintFitTests: XCTestCase {
  private let sizes: [DynamicTypeSize] = [.large, .xxxLarge, .accessibility3, .accessibility5]

  private struct StripProbe: View {
    @ScaledMetric(relativeTo: .body) private var strip = TileLayout.titleHeight

    var body: some View { Color.clear.frame(width: 1, height: strip) }
  }

  private func measure(_ view: some View, at size: DynamicTypeSize) -> CGSize {
    UIHostingController(rootView: view.dynamicTypeSize(size)).sizeThatFits(in: CGSize(width: 2000, height: 400))
  }

  func testThePairKeeps44OnEachSideBetweenTheLowerTitlesOfFourWhileItIsOneLine() {
    var fitted = 0
    for size in sizes {
      let strip = Double(measure(StripProbe(), at: size).height)
      guard !TileLayout.splitsHint(forPictures: 4, strip: strip) else { continue }
      let pair = Double(measure(ControlsHintLabel(), at: size).width)
      let room = TileLayout.hint(forPictures: 4, strip: strip).width
      XCTAssertLessThanOrEqual(pair + 88, room, "\(size): the pair is \(pair) wide, \(room) are free")
      fitted += 1
    }
    XCTAssertGreaterThan(fitted, 0, "no size was one line")
  }

  func testTwoAndThreeFitTheirRoomAtEveryTextSize() {
    for size in sizes {
      let strip = Double(measure(StripProbe(), at: size).height)
      let pair = Double(measure(ControlsHintLabel(), at: size).width)
      for count in 2 ... 3 {
        XCTAssertLessThanOrEqual(pair, TileLayout.hint(forPictures: count, strip: strip).width, "\(size), \(count) pictures")
      }
    }
  }

  func testASplitFitsControlsBetweenTheLowerTitlesAndFullScreenOnTheLineBetweenTheRows() throws {
    var split = 0
    for size in sizes {
      let strip = Double(measure(StripProbe(), at: size).height)
      guard TileLayout.splitsHint(forPictures: 4, strip: strip) else { continue }
      split += 1
      let controls = Double(measure(ControlsHintLabel(includesFullScreen: false), at: size).width)
      XCTAssertLessThanOrEqual(controls, TileLayout.hint(forPictures: 4, strip: strip).width, "\(size): Controls")
      let place = try XCTUnwrap(TileLayout.fullScreenHint(forPictures: 4, strip: strip, moreLineInUse: false))
      let fullScreen = measure(RemoteLabelView(label: .fullScreen), at: size)
      XCTAssertLessThanOrEqual(Double(fullScreen.width), place.width, "\(size): Full Screen")
      XCTAssertLessThanOrEqual(Double(fullScreen.height), place.height, "\(size): Full Screen is taller than its line")
    }
    XCTAssertGreaterThan(split, 0, "no size split")
  }

  func testFullScreenAloneTakesNoRoomForAControlsLabelThatIsNotTrue() {
    XCTAssertEqual(
      measure(ControlsHintLabel(showsControls: false), at: .large).width,
      measure(RemoteLabelView(label: .fullScreen), at: .large).width, accuracy: 1, "Full Screen is off centre"
    )
  }
}
