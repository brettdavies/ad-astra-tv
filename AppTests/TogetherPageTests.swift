import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class TogetherPageTests: XCTestCase {
  private func makeRig(_ ids: [String] = ["a", "b", "c", "d"], rockets: [String: String] = [:]) throws -> TogetherPageRig {
    let rig = try TogetherPageRig(ids: ids, rockets: rockets, test: self)
    try rig.serveFiles()
    return rig
  }

  private func page(_ rig: TogetherPageRig) -> LaunchPage {
    rig.services.togetherPage(rig.together.choice, at: rig.services.time.now, calendar: .autoupdatingCurrent)
  }

  private func plan(_ rig: TogetherPageRig) throws -> TogetherPlan {
    try XCTUnwrap(rig.model.togetherPlan)
  }

  func testTheCardIsOfferedWithTwoLaunchesAndLeavesWithOne() async throws {
    for (ids, offered) in [(["a", "b"], true), (["a"], false)] {
      let rig = try makeRig(ids)
      rig.model.start()
      let ready = await waitUntil { rig.model.screen.name == "gallery" }
      XCTAssertTrue(ready)
      XCTAssertEqual(rig.services.offersTogether, offered, "\(ids.count) launches")
      let cards = GalleryCards.shown(hasStills: true, isDimmed: false, offersTogether: rig.services.offersTogether)
      XCTAssertEqual(cards.map(\.name), offered ? ["Launch Together", "All Videos"] : ["All Videos"])
    }
  }

  func testTheCardOpensThePageAndItsIconLoads() throws {
    let card = try XCTUnwrap(GalleryCards.shown(hasStills: true, isDimmed: false, offersTogether: true).first)

    XCTAssertEqual(card.focus, .launchTogether)
    XCTAssertEqual(card.line, "2 to 4 launches, lifting off at once")
    XCTAssertEqual(card.spoken, "Launch Together, 2 to 4 launches, lifting off at once")
    guard case .launchTogether = card.action else { return XCTFail("the card does not ask for the page") }
    XCTAssertTrue(card.isDrawing)
    XCTAssertNotNil(UIImage(named: card.icon), "\(card.icon) is not in the asset catalog")
  }

  func testChoosingTakingOutAndAFifth() async throws {
    let rig = try makeRig(["a", "b", "c", "d", "e"])
    await rig.openPage()
    var answers: [TogetherChoices.Answer] = []
    for id in ["a", "b", "c", "d", "e"] { answers.append(rig.together.press(id)) }
    XCTAssertEqual(answers, [.chosen, .chosen, .chosen, .chosen, .full])
    XCTAssertEqual(rig.together.choices.ids, ["a", "b", "c", "d"])
    XCTAssertEqual(rig.together.press("b"), .removed)
    XCTAssertEqual(rig.together.choices.ids, ["a", "c", "d"])
    XCTAssertEqual(try plan(rig).chosen.map(\.id), ["a", "c", "d"])
  }

  func testChangingAMenuKeepsWhatIsChosen() async throws {
    let rig = try makeRig(["a", "b", "c"], rockets: ["a": "starship", "b": "falcon-9", "c": "falcon-9"])
    await rig.openPage()
    rig.choose(["a", "b"])
    XCTAssertEqual(page(rig).videos.count, 3)

    rig.together.choice = LaunchChoice(rocket: .starship)

    XCTAssertEqual(page(rig).videos.map(\.id), ["a"])
    XCTAssertEqual(rig.together.choices.ids, ["a", "b"])
    XCTAssertEqual(try plan(rig).start.map(\.id), ["a", "b"], "a chosen launch left the page and Start forgot it")
  }

  func testTheReadyMadePairFollowsTheMenusAndTheChoicesReplaceIt() async throws {
    let rig = try makeRig(["a", "b", "c"], rockets: ["a": "starship", "b": "falcon-9", "c": "falcon-9"])
    await rig.openPage()
    XCTAssertEqual(try plan(rig).pair.map(\.id), [], "the newest rocket has no second launch")
    XCTAssertEqual(try plan(rig).start.map(\.id), [])

    rig.together.choice = LaunchChoice(rocket: .falcon9)
    XCTAssertEqual(try plan(rig).start.map(\.id), ["b", "c"])
    rig.choose(["c", "b"])

    XCTAssertEqual(try plan(rig).start.map(\.id), ["c", "b"])
    XCTAssertEqual(try plan(rig).listed.map(\.id), ["c", "b"])
  }

  func testOneChosenLeavesStartOffAndAnIdThatLeftTheCatalogIsDropped() async throws {
    let rig = try makeRig()
    await rig.openPage()
    rig.choose(["a"])
    XCTAssertFalse(try plan(rig).canStart)
    rig.choose(["b"])
    XCTAssertTrue(try plan(rig).canStart)

    try rig.together.sync(plan(rig), in: Catalog(generatedAt: ManifestFeed.now, refreshSeconds: 60, videos: [], launches: []), store: rig.services.launches)

    XCTAssertEqual(rig.together.choices.ids, [], "ids that are not in the Catalog stayed")
  }

  func testFocusAfterAChosenLaunchLeavesTheList() {
    typealias Model = TogetherModel
    XCTAssertEqual(Model.target(afterRemovingAt: 1, remaining: ["a", "c", "d"], hasPair: false), .row("c"))
    XCTAssertEqual(Model.target(afterRemovingAt: 3, remaining: ["a", "b", "c"], hasPair: false), .start)
    XCTAssertEqual(Model.target(afterRemovingAt: 1, remaining: ["a"], hasPair: false), .row("a"), "Start is off")
    XCTAssertEqual(Model.target(afterRemovingAt: 0, remaining: [], hasPair: true), .start, "the pair is on")
    XCTAssertEqual(Model.target(afterRemovingAt: 0, remaining: [], hasPair: false), .still, "nothing is left in the list")
  }

  func testAChosenStillIsSpokenWithItsPlaceAndItsDate() {
    let video = Video(
      id: "a", kind: .broadcast, title: "Starship Flight 16", description: "", date: ManifestFeed.now, state: .ended,
      streamURL: nil, durationSeconds: 3600, launchID: "l"
    )
    let plain = StillRowItem(video: video, placeSeconds: nil, now: ManifestFeed.now, calendar: .current, showsDate: true)
    let chosen = StillRowItem(
      video: video, placeSeconds: nil, now: ManifestFeed.now, calendar: .current, showsDate: true, chosenPosition: 1
    )

    XCTAssertEqual(chosen.label, plain.label + ", chosen, 1 of 4")
    XCTAssertEqual(plain.caption, chosen.caption)
  }
}
