@testable import AdAstraCore
import XCTest

final class TopLineContentTests: XCTestCase {
  private typealias Line = TopLineContent

  private let launch = Line.First.nextLaunch(launchID: "L1", text: "Next Launch, today at 2:02 PM")
  private let live = Line.First.watchLive(name: "USSF-494 Mission")

  private func video(_ id: String, short: String? = nil) -> Video {
    Video(
      id: id, kind: .broadcast, title: "\(id) Mission", shortTitle: short, description: "",
      date: ManifestBuilder.date("2026-12-23T19:00:00Z"), state: .live
    )
  }

  func testWithFocusOnTheLineEveryKindOfChangeIsHeldBack() {
    let current = Line(first: launch, hasMultiview: true)
    let changes = [
      Line(first: live, hasMultiview: true),
      Line(first: nil, hasMultiview: true),
      Line(first: .nextLaunch(launchID: "L1", text: "Next Launch, today at 2:03 PM"), hasMultiview: true),
      Line(first: .nextLaunch(launchID: "L2", text: "Next Launch, today at 2:02 PM"), hasMultiview: true),
      Line(first: launch, hasMultiview: false),
    ]
    for wanted in changes {
      XCTAssertEqual(Line.next(current: current, wanted: wanted, hasFocus: true), current, "\(wanted)")
    }
    let withoutMultiview = Line(first: nil, hasMultiview: false)
    XCTAssertEqual(
      Line.next(current: withoutMultiview, wanted: Line(first: live, hasMultiview: true), hasFocus: true), withoutMultiview
    )
  }

  func testABroadcastThatGoesLiveUnderFocusAddsItsButtonWhichGoesWhenItEndsUnlessItHasFocus() {
    let (old, new) = (video("old"), video("new"))
    let held = Line(first: launch, hasMultiview: true)
    func next(_ current: Line, live: [Video], addedHasFocus: Bool = false, hasFocus: Bool = true) -> Line {
      let wanted = GalleryRules.topLine(live: live, nextLaunch: nil, hasMultiview: true)
      return Line.next(current: current, wanted: wanted, hasFocus: hasFocus, addedHasFocus: addedHasFocus)
    }
    let added = next(held, live: [new])
    XCTAssertEqual(added.added?.id, "new")
    XCTAssertEqual(added.first, launch)
    XCTAssertEqual(next(added, live: []), held)
    XCTAssertEqual(next(added, live: [], addedHasFocus: true), added)
    XCTAssertEqual(next(added, live: [video("newer"), new]), added, "the button changed its broadcast under focus")
    XCTAssertNil(next(added, live: [new], hasFocus: false).added)
    let watching = next(held, live: [old], hasFocus: false)
    XCTAssertNil(next(watching, live: [old]).added, "a broadcast the line already offers was added")
    XCTAssertEqual(next(watching, live: [new, old]).added?.id, "new")
  }

  func testWithoutFocusTheLineTakesWhatIsWanted() {
    let current = Line(first: launch, hasMultiview: true)
    for wanted in [Line(first: live, hasMultiview: true), Line(first: nil, hasMultiview: false), current] {
      XCTAssertEqual(Line.next(current: current, wanted: wanted, hasFocus: false), wanted)
    }
  }

  func testWatchLiveNamesTheBroadcastOrCountsTwoOrMore() {
    let one = GalleryRules.topLine(live: [video("USSF-494", short: "USSF-494")], nextLaunch: nil, hasMultiview: true)
    XCTAssertEqual(one.first?.label, "Watch Live, USSF-494")
    let long = GalleryRules.topLine(live: [video("USSF-494")], nextLaunch: nil, hasMultiview: true)
    XCTAssertEqual(long.first?.label, "Watch Live, USSF-494 Mission")
    let two = GalleryRules.topLine(live: [video("a"), video("b")], nextLaunch: nil, hasMultiview: true)
    XCTAssertEqual(two.first?.label, "Watch Live, 2 broadcasts")
    let five = GalleryRules.topLine(live: (1 ... 5).map { video("v\($0)") }, nextLaunch: nil, hasMultiview: true)
    XCTAssertEqual(five.first?.label, "Watch Live, 5 broadcasts")
  }

  func testSomethingLiveOutranksTheNextLaunchAndNeitherLeavesMultiviewFirst() {
    let next = (launchID: "L1", text: "Next Launch, today at 2:02 PM")

    XCTAssertEqual(GalleryRules.topLine(live: [video("a")], nextLaunch: next, hasMultiview: true).first, .watchLive(name: "a Mission"))
    XCTAssertEqual(GalleryRules.topLine(live: [], nextLaunch: next, hasMultiview: true).first, launch)
    XCTAssertEqual(GalleryRules.topLine(live: [], nextLaunch: next, hasMultiview: true).first?.label, next.text)
    XCTAssertNil(GalleryRules.topLine(live: [], nextLaunch: nil, hasMultiview: true).first)
    XCTAssertTrue(GalleryRules.topLine(live: [], nextLaunch: nil, hasMultiview: true).hasMultiview)
    XCTAssertFalse(GalleryRules.topLine(live: [], nextLaunch: nil, hasMultiview: false).hasMultiview)
  }
}
