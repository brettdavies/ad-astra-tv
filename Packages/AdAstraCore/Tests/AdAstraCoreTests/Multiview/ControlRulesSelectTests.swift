@testable import AdAstraCore
import XCTest

final class ControlRulesSelectTests: XCTestCase {
  private let phases: [TilePhase] = [.opening, .playing, .reconnecting, .ended, .cannotPlay]

  func testSelectOpensFullScreenOnlyOnAPictureThatIsOpeningOrPlaying() {
    for phase in phases {
      let works = phase == .opening || phase == .playing
      for count in 1 ... 4 {
        XCTAssertEqual(ControlRules.selectOpensFullScreen(phase, controlsOpen: false, pictures: count), works, "\(phase), \(count)")
      }
    }
  }

  func testWithTheControlsOpenSelectGoesToThemUnlessOnePictureIsAllThereIs() {
    for phase in phases {
      for count in 2 ... 4 {
        XCTAssertFalse(ControlRules.selectOpensFullScreen(phase, controlsOpen: true, pictures: count), "\(phase), \(count)")
      }
      XCTAssertEqual(ControlRules.selectOpensFullScreen(phase, controlsOpen: true, pictures: 1), phase.canGoFullScreen)
    }
  }

  func testAPictureSpeaksOnlyTheHintsThatApply() {
    let both = ControlRules.tileHint(opensFullScreen: true, opensControlsOnDown: true)
    XCTAssertEqual(both, "\(ControlRules.opensFullScreen) \(ControlRules.pressDownForControls)")
    XCTAssertEqual(ControlRules.tileHint(opensFullScreen: true, opensControlsOnDown: false), ControlRules.opensFullScreen)
    XCTAssertEqual(ControlRules.tileHint(opensFullScreen: false, opensControlsOnDown: true), ControlRules.pressDownForControls)
    XCTAssertEqual(ControlRules.tileHint(opensFullScreen: false, opensControlsOnDown: false), "")
  }
}
