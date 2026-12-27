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

  func testTimersAreHeldOnlyWhileVoiceOverIsOn() {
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
    XCTAssertFalse(state.holdsTimers, "the timers stayed off with VoiceOver off")
  }

  func testTheScreenStaysAwakeUntilEveryReasonIsRemoved() {
    let wake = WakeLock()
    addTeardownBlock { UIApplication.shared.isIdleTimerDisabled = false }
    wake.add("a")
    wake.add("b")
    wake.remove("a")
    XCTAssertTrue(UIApplication.shared.isIdleTimerDisabled, "one reason removed, but not awake")

    wake.remove("b")
    XCTAssertFalse(UIApplication.shared.isIdleTimerDisabled, "both reasons removed, but awake")
  }
}
