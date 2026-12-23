@testable import AdAstraTV
import UIKit
import XCTest

@MainActor
final class AssistiveStateTests: XCTestCase {
  func testNothingHoldsTheTimersByDefault() {
    let state = AssistiveState()
    XCTAssertFalse(state.voiceOver)
    XCTAssertFalse(state.holdsTimers)
  }

  func testTimersStayHeldAfterVoiceOverTurnsOff() {
    let defaults = UserDefaults.standard
    defaults.set("YES", forKey: "AATVoiceOver")
    addTeardownBlock { UserDefaults.standard.removeObject(forKey: "AATVoiceOver") }
    let state = AssistiveState()
    XCTAssertTrue(state.voiceOver)
    XCTAssertTrue(state.holdsTimers)

    defaults.set("NO", forKey: "AATVoiceOver")
    NotificationCenter.default.post(name: UIAccessibility.voiceOverStatusDidChangeNotification, object: nil)
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.3))

    XCTAssertFalse(state.voiceOver)
    XCTAssertTrue(state.holdsTimers)
  }
}
