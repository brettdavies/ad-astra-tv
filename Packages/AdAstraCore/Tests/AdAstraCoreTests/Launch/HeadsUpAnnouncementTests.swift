@testable import AdAstraCore
import XCTest

final class HeadsUpAnnouncementTests: XCTestCase {
  private func run(_ statuses: [LaunchStatus?]) -> [String?] {
    var announcer = HeadsUpAnnouncer()
    return statuses.map { announcer.words(status: $0, title: "Sample Flight") }
  }

  func testTheStatusFoundOnOpeningIsNeverAnnounced() {
    for status in [LaunchStatus.scheduled, .holding, .scrubbed, .liftedOff] {
      XCTAssertEqual(run([status, status]), [nil, nil], "\(status)")
    }
  }

  func testAHoldBeginningRunningAgainAndCalledOffAreEachAnnouncedOnce() {
    let words = run([.scheduled, .scheduled, .holding, .holding, .scheduled, .scheduled, .scrubbed, .scrubbed])
    XCTAssertEqual(words, [
      nil, nil, "Sample Flight: countdown on hold.", nil, "Sample Flight: countdown running again.", nil,
      "Sample Flight: launch called off.", nil,
    ])
  }

  func testCalledOffIsAnnouncedAsScrubbedWithTheTermsOn() {
    var announcer = HeadsUpAnnouncer()
    let words = LaunchWords(usesTerms: true)
    XCTAssertNil(announcer.words(status: .scheduled, title: "Sample Flight", words: words))
    XCTAssertEqual(
      announcer.words(status: .scrubbed, title: "Sample Flight", words: words), "Sample Flight: launch scrubbed."
    )
    XCTAssertEqual(
      announcer.words(status: .holding, title: "Sample Flight", words: words), "Sample Flight: countdown on hold."
    )
  }

  func testCalledOffAfterAHoldIsAnnounced() {
    XCTAssertEqual(run([.holding, .scrubbed]), [nil, "Sample Flight: launch called off."])
  }

  func testACalledOffLaunchScheduledAgainAnnouncesNothing() {
    XCTAssertEqual(run([.scrubbed, .scheduled]), [nil, nil])
  }

  func testLiftingOffAnnouncesNothing() {
    XCTAssertEqual(run([.scheduled, .liftedOff]), [nil, nil])
    XCTAssertEqual(run([.holding, .liftedOff]), [nil, nil])
  }

  func testAMissingFileSaysNothingAndKeepsWhatWasSeen() {
    XCTAssertEqual(run([nil, .scheduled, nil, .holding]), [nil, nil, nil, "Sample Flight: countdown on hold."])
  }

  func testTheFirstFileAfterNoneIsTheStatusFoundOnOpening() {
    XCTAssertEqual(run([nil, nil, .holding, .holding]), [nil, nil, nil, nil])
  }
}
