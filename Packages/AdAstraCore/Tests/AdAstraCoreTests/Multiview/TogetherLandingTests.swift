@testable import AdAstraCore
import XCTest

final class TogetherLandingTests: XCTestCase {
  private let liftoff = TogetherFixture.liftoff
  private var zero: Date { liftoff.addingTimeInterval(420) }

  private func catch_(_ title: String, at: Int) -> LaunchEvent {
    LaunchEvent(kind: .landCatch, title: title, at: at, isConfirmed: true, isSignedOff: true)
  }

  private func moments(_ events: [LaunchEvent]) -> [Moment] {
    Moments.list(from: TogetherFixture.file(events: events), liveEdge: nil)
  }

  private func file(_ events: [LaunchEvent], exact: Date? = nil) -> (Video) -> LaunchFile? {
    { _ in TogetherFixture.file(events: events, liftoffExactAt: exact) }
  }

  func testTheZeroIsLiftoffInLaunchAndTheLandingInLand() {
    let exact = liftoff.addingTimeInterval(0.4)
    let file = TogetherFixture.file(events: [catch_("Booster Catch", at: 420)], liftoffExactAt: exact)
    let video = TogetherFixture.past("a")
    XCTAssertEqual(TogetherRules.zero(of: video, file: file, mode: .launch), exact)
    XCTAssertEqual(TogetherRules.zero(of: video, file: file, mode: .land(.booster)), liftoff.addingTimeInterval(420.4))
    XCTAssertNil(TogetherRules.zero(of: video, file: file, mode: .land(.ship)))
  }

  func testAModeIsOfferedOnlyWithTwoOrMoreAndEveryPictureTakingPart() {
    let videos = [TogetherFixture.past("a"), TogetherFixture.past("b")]
    let landing = file([catch_("Booster Catch", at: 420)])
    XCTAssertTrue(TogetherRules.isOffered(for: videos, mode: .land(.booster), file: landing))
    XCTAssertFalse(TogetherRules.isOffered(for: videos, mode: .land(.ship), file: landing))
    XCTAssertTrue(TogetherRules.isOffered(for: videos, mode: .launch, file: landing))
    XCTAssertFalse(TogetherRules.isOffered(for: [videos[0]], mode: .land(.booster), file: landing))
    let oneLacks: (Video) -> LaunchFile? = { $0.id == "a" ? landing($0) : TogetherFixture.file() }
    XCTAssertFalse(TogetherRules.isOffered(for: videos, mode: .land(.booster), file: oneLacks))
    XCTAssertTrue(TogetherRules.isOffered(for: videos, mode: .launch, file: oneLacks))
  }

  func testALandStartsSixtySecondsBeforeOrAtTheShortestLeadIn() {
    let mode = TogetherMode.land(.booster)
    XCTAssertEqual(TogetherRules.startClock(leadIns: [2816, 2972], mode: mode), -60)
    XCTAssertEqual(TogetherRules.startClock(leadIns: [], mode: mode), -60)
    XCTAssertEqual(TogetherRules.startClock(leadIns: [2816, 20], mode: mode), -20)
    XCTAssertEqual(TogetherRules.startClock(leadIns: [60, 61], mode: mode), -60)
    XCTAssertEqual(TogetherRules.startClock(leadIns: [0], mode: mode), 0)
    XCTAssertEqual(TogetherRules.startClock(leadIns: [2816, 2972], mode: .launch), -30)
  }

  func testAMomentsNameCountsFromTheLandingAndLiftoffIsBeforeIt() {
    let list = moments([catch_("Booster Catch", at: 420), LaunchEvent(title: "Max Q", at: 58)])
    let mode = TogetherMode.land(.booster)
    XCTAssertEqual(TogetherRules.name(at: -420, in: list, zero: zero, mode: mode), "Liftoff")
    XCTAssertEqual(TogetherRules.name(at: -401, in: list, zero: zero, mode: mode), "Liftoff")
    XCTAssertNil(TogetherRules.name(at: -399, in: list, zero: zero, mode: mode))
    XCTAssertEqual(TogetherRules.name(at: -362, in: list, zero: zero, mode: mode), "Max Q")
    XCTAssertNil(TogetherRules.name(at: -1, in: list, zero: zero, mode: mode))
    XCTAssertEqual(TogetherRules.name(at: 0, in: list, zero: zero, mode: mode), "Booster Catch")
    XCTAssertEqual(TogetherRules.name(at: 19.9, in: list, zero: zero, mode: mode), "Booster Catch")
    XCTAssertNil(TogetherRules.name(at: 20, in: list, zero: zero, mode: mode))
  }

  func testTheNextMomentInLandCountsLiftoffBeforeTheLandingAndNotAtZero() {
    let list = moments([catch_("Booster Catch", at: 420), LaunchEvent(title: "Deorbit Burn", at: 900)])
    let pictures = [(zero: zero, moments: list)]
    let mode = TogetherMode.land(.booster)
    XCTAssertEqual(TogetherRules.nextMoment(after: -500, in: pictures, mode: mode), -440)
    XCTAssertEqual(TogetherRules.nextMoment(after: -60, in: pictures, mode: mode), -10)
    XCTAssertEqual(TogetherRules.nextMoment(after: 0, in: pictures, mode: mode), 470)
    XCTAssertNil(TogetherRules.nextMoment(after: 470, in: pictures, mode: mode))
  }

  func testALandingWithoutItsOwnTimeIsAtZeroWhenTheLiftoffIsAFractionOfASecondLate() {
    let exact = liftoff.addingTimeInterval(0.4)
    let list = Moments.list(
      from: TogetherFixture.file(events: [catch_("Booster Catch", at: 420)], liftoffExactAt: exact), liveEdge: nil
    )
    let landingZero = exact.addingTimeInterval(420)
    let mode = TogetherMode.land(.booster)
    XCTAssertNil(TogetherRules.name(at: -0.2, in: list, zero: landingZero, mode: mode))
    XCTAssertEqual(TogetherRules.name(at: 0, in: list, zero: landingZero, mode: mode), "Booster Catch")
    XCTAssertEqual(TogetherRules.nextMoment(after: -60, in: [(zero: landingZero, moments: list)], mode: mode), -10)
  }

  func testALandingAFullSecondFromTheZeroKeepsItsOwnTime() {
    let list = moments([catch_("Booster Catch", at: 420), catch_("Booster Splashdown", at: 421)])
    let mode = TogetherMode.land(.booster)
    XCTAssertEqual(TogetherRules.clock(of: list[3], zero: zero, mode: mode), 1)
    XCTAssertEqual(TogetherRules.clock(of: list[2], zero: zero, mode: mode), 0)
  }

  func testEachPicturesOwnLandingNamesItAtTheSameSharedClock() {
    let catchList = moments([catch_("Booster Catch", at: 420)])
    let splashList = moments([catch_("Booster Splashdown", at: 380)])
    let splashZero = liftoff.addingTimeInterval(380)
    let mode = TogetherMode.land(.booster)
    XCTAssertEqual(TogetherRules.name(at: 5, in: catchList, zero: zero, mode: mode), "Booster Catch")
    XCTAssertEqual(TogetherRules.name(at: 5, in: splashList, zero: splashZero, mode: mode), "Booster Splashdown")
    let pictures = [(zero: zero, moments: catchList), (zero: splashZero, moments: splashList)]
    XCTAssertEqual(TogetherRules.nextMoment(after: -60, in: pictures, mode: mode), -10)
  }

  func testTheClockReadsLikeALandingNeverLikeALaunch() {
    let mode = TogetherMode.land(.booster)
    XCTAssertEqual(TogetherRules.clockText(-24, mode: mode, usesTerms: true), "Landing in 0:24")
    XCTAssertEqual(TogetherRules.clockText(0, mode: mode, usesTerms: true), "Landing")
    XCTAssertEqual(TogetherRules.clockText(12, mode: mode, usesTerms: true), "0:12 after landing")
    XCTAssertEqual(TogetherRules.clockSpoken(-24, mode: mode, usesTerms: true), "Landing in 24 seconds")
    XCTAssertEqual(TogetherRules.clockSpoken(12, mode: .land(.ship), usesTerms: true), "12 seconds after landing")
    XCTAssertEqual(TogetherRules.clockText(-24, mode: .launch, usesTerms: true), "T-0:24")
    XCTAssertEqual(TogetherRules.clockSpoken(-30, mode: .launch, usesTerms: true), "30 seconds before liftoff")
    XCTAssertEqual(TogetherRules.clockText(-17.5, mode: .launch, usesTerms: false), "Liftoff in 0:18")
    XCTAssertEqual(TogetherRules.clockSpoken(-17.5, mode: .launch, usesTerms: false), "Liftoff in 18 seconds")
  }

  private func box(_ count: Int, mode: TogetherMode) -> TileRect {
    TogetherRules.clockFrame(forPictures: count, strip: TileLayout.titleHeight, mode: mode, usesTerms: true)
  }

  func testTheLandingClockIs380WideAndSitsWhereTheLaunchClockDoes() {
    for count in 2 ... 4 {
      let launch = box(count, mode: .launch)
      let land = box(count, mode: .land(.booster))
      XCTAssertEqual(launch.width, 200)
      XCTAssertEqual(land.width, 380)
      XCTAssertEqual(land.height, launch.height)
      XCTAssertEqual(land.y, launch.y)
      XCTAssertEqual(land.x + land.width / 2, launch.x + launch.width / 2, accuracy: 1e-9, "\(count)")
    }
    XCTAssertEqual(box(2, mode: .land(.ship)).x, 770, accuracy: 0.5)
    XCTAssertEqual(box(3, mode: .land(.ship)).x, 770, accuracy: 0.5)
    XCTAssertEqual(box(4, mode: .land(.ship)).x, 770, accuracy: 0.5)
  }

  func testInFourTheUpperTitlesGive170BesideTheLandingClockAndTheLowerOnesGive200ForTheHint() {
    let mode = TogetherMode.land(.booster)
    XCTAssertEqual(TogetherRules.titleInsets(forPicture: 0, ofPictures: 4, mode: mode, usesTerms: true), TitleInsets(leading: 0, trailing: 170))
    XCTAssertEqual(TogetherRules.titleInsets(forPicture: 1, ofPictures: 4, mode: mode, usesTerms: true), TitleInsets(leading: 170, trailing: 0))
    XCTAssertEqual(TogetherRules.titleInsets(forPicture: 2, ofPictures: 4, mode: mode, usesTerms: true), TitleInsets(leading: 0, trailing: 200))
    XCTAssertEqual(TogetherRules.titleInsets(forPicture: 3, ofPictures: 4, mode: mode, usesTerms: true), TitleInsets(leading: 200, trailing: 0))
    for count in 2 ... 3 {
      for index in 0 ..< count {
        XCTAssertEqual(TogetherRules.titleInsets(forPicture: index, ofPictures: count, mode: mode, usesTerms: true), TitleInsets(leading: 0, trailing: 0))
      }
    }
    XCTAssertEqual(TogetherRules.titleInsets(forPicture: 0, ofPictures: 4, mode: .launch, usesTerms: true), TitleInsets(leading: 0, trailing: 80))
  }
}
