@testable import AdAstraCore
import AdAstraTestSupport
import XCTest

@MainActor
final class GalleryRulesNoticeWordsTests: XCTestCase {
  private var isHeld = false

  private func words(time: ManualTime, holdsTimers: @escaping @MainActor () -> Bool = { false }) -> NoticeWords {
    NoticeWords(time: time, holdsTimers: holdsTimers)
  }

  private func shown(_ words: NoticeWords, time: ManualTime) async {
    words.show()
    let isTiming = await waitUntil { time.pendingSleepers > 0 }
    XCTAssertTrue(isTiming, "the words never started their 15 seconds")
  }

  func testTheWordsAreHiddenUntilSomethingGoesLive() {
    XCTAssertFalse(words(time: ManualTime()).isShowing)
  }

  func testTheWordsStayForFifteenSecondsThenLeave() async {
    let time = ManualTime()
    let words = words(time: time)
    await shown(words, time: time)

    XCTAssertTrue(words.isShowing)
    await time.advance(by: 14.9)
    XCTAssertTrue(words.isShowing)
    await time.advance(by: 0.1)
    XCTAssertFalse(words.isShowing)
  }

  func testAnotherBroadcastGoingLiveRestartsTheFifteenSeconds() async {
    let time = ManualTime()
    let words = words(time: time)
    await shown(words, time: time)
    await time.advance(by: 10)

    await shown(words, time: time)
    await time.advance(by: 10)

    XCTAssertTrue(words.isShowing, "20 seconds after the first, 10 after the second")
    await time.advance(by: 5)
    XCTAssertFalse(words.isShowing)
  }

  func testWithVoiceOverOrSwitchControlTheWordsStay() async {
    let time = ManualTime()
    let words = words(time: time, holdsTimers: { true })
    await shown(words, time: time)

    await time.advance(by: 600)

    XCTAssertTrue(words.isShowing)
  }

  func testTheWordsLeaveOnTheirOwnOnceTimersAreNoLongerHeld() async {
    let time = ManualTime()
    isHeld = true
    let words = words(time: time, holdsTimers: { self.isHeld })
    await shown(words, time: time)
    await time.advance(by: 15)
    isHeld = false
    let isTiming = await waitUntil { time.pendingSleepers > 0 }

    XCTAssertTrue(isTiming, "the 15 seconds did not start again")
    await time.advance(by: 15)
    XCTAssertFalse(words.isShowing)
  }

  func testNothingLiveAnyMoreRemovesTheWordsAtOnceEvenWhenTimersAreHeld() async {
    let time = ManualTime()
    let words = words(time: time, holdsTimers: { true })
    await shown(words, time: time)

    words.hide()

    XCTAssertFalse(words.isShowing)
    XCTAssertEqual(time.pendingSleepers, 0)
  }
}
