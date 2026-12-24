@testable import AdAstraCore
import XCTest

final class LaunchWordsSpeechTests: XCTestCase {
  func testEachShortFormIsSaidInFull() {
    let cases = [
      ("Booster RUD", "Booster rapid unscheduled disassembly"),
      ("Ship RUD", "Ship rapid unscheduled disassembly"),
      ("ASDS Landing", "drone ship Landing"),
      ("RTLS Landing", "return to launch site Landing"),
      ("SECO", "second engine cutoff"),
    ]
    for (shown, said) in cases { XCTAssertEqual(LaunchWords.spoken(shown), said) }
  }

  func testAShortFormInsideAHeadsUpIsSaidInFull() {
    XCTAssertEqual(
      LaunchWords.spoken("Booster RUD coming up"), "Booster rapid unscheduled disassembly coming up"
    )
    XCTAssertEqual(LaunchWords.spoken("SECO in about 2 min"), "second engine cutoff in about 2 min")
    XCTAssertEqual(LaunchWords.spoken("ASDS Landing in about 5 min"), "drone ship Landing in about 5 min")
  }

  func testTheClockIsSaidAsAMinusCount() {
    XCTAssertEqual(LaunchWords.spoken("T-4:10"), "T minus 4 minutes 10 seconds")
    XCTAssertEqual(LaunchWords.spoken("T-14:05"), "T minus 14 minutes 5 seconds")
    XCTAssertEqual(LaunchWords.spoken("T-0:21"), "T minus 21 seconds")
    XCTAssertEqual(LaunchWords.spoken("T-1:04:10"), "T minus 1 hour 4 minutes 10 seconds")
    XCTAssertEqual(LaunchWords.spoken("T-1:00"), "T minus 1 minute")
  }

  func testOnlyWholeWordsAreReplaced() {
    for text in ["RUDE", "SECONDS", "XRTLS", "ASDSX", "rud", "Seco", "AT-4:10", "T-4:10x", "T-4:75", "T+6:32", "T-minus"] {
      XCTAssertEqual(LaunchWords.spoken(text), text)
    }
  }

  func testOtherTextComesBackAsItWas() {
    for text in [
      "Starship Flight 16: launch called off.", "Booster Catch, 3 of 5.", "Liftoff in 4:10", "Max Q in about 1 min", "",
    ] {
      XCTAssertEqual(LaunchWords.spoken(text), text)
    }
  }
}
