@testable import AdAstraCore
import XCTest

final class TogetherWordsTests: XCTestCase {
  private typealias Build = TogetherBuilder

  private let sixteen = Build.video("a", short: "Starship Flight 16")
  private let fifteen = Build.video("b", short: "Starship Flight 15")
  private let third = Build.video("c", short: "Starlink 6-8")
  private let fourth = Build.video("d")

  func testTheHeadingForEachNumberChosen() {
    XCTAssertEqual(
      (0 ... 4).map(TogetherWords.heading(chosen:)),
      ["Choose 2 to 4", "1 chosen", "2 chosen", "3 chosen", "4 chosen"]
    )
  }

  func testTheLineForEachNumberChosen() {
    XCTAssertEqual(
      (0 ... 4).map { TogetherWords.line(chosen: $0, hasPair: true) },
      ["Or start with these two", "Choose at least 1 more", "Up to 2 more", "Up to 1 more", "That is the most"]
    )
  }

  func testTheLineIsEmptyWithNoneChosenAndNoPair() {
    XCTAssertEqual(TogetherWords.line(chosen: 0, hasPair: false), "")
    XCTAssertEqual(TogetherWords.line(chosen: 2, hasPair: false), "Up to 2 more")
  }

  func testStartNamesTwoLaunchesByTheirShortTitles() {
    XCTAssertEqual(
      TogetherWords.startLabel(for: [sixteen, fifteen]), "Start with Starship Flight 16 and Starship Flight 15"
    )
  }

  func testStartFallsBackToTheFullTitle() {
    XCTAssertEqual(TogetherWords.startLabel(for: [sixteen, fourth]), "Start with Starship Flight 16 and Title d")
  }

  func testStartListsThreeAndFourLaunches() {
    XCTAssertEqual(
      TogetherWords.startLabel(for: [sixteen, fifteen, third]),
      "Start with Starship Flight 16, Starship Flight 15 and Starlink 6-8"
    )
    XCTAssertEqual(
      TogetherWords.startLabel(for: [sixteen, fifteen, third, fourth]),
      "Start with Starship Flight 16, Starship Flight 15, Starlink 6-8 and Title d"
    )
  }

  func testStartHasNoNamesBeforeTwoLaunches() {
    XCTAssertEqual(TogetherWords.startLabel(for: []), "Start")
    XCTAssertEqual(TogetherWords.startLabel(for: [sixteen]), "Start")
  }

  func testStartAsksForOneMoreOnlyWithOneChosen() {
    XCTAssertEqual(TogetherWords.startHint(chosen: 1), "choose at least 1 more")
    XCTAssertEqual((0 ... 4).filter { $0 != 1 }.map(TogetherWords.startHint(chosen:)), [nil, nil, nil, nil])
  }

  func testAChosenLaunchSaysItsPlaceOutOfFour() {
    XCTAssertEqual(TogetherWords.chosenLabel(position: 1), "chosen, 1 of 4")
    XCTAssertEqual(TogetherWords.chosenLabel(position: 4), "chosen, 4 of 4")
  }

  func testTheListNamesTheLaunchThenItsPlaceThenWhatAPressDoes() {
    XCTAssertEqual(
      TogetherWords.listLabel(for: sixteen, position: 1), "Starship Flight 16, chosen, 1 of 4, press to remove"
    )
    XCTAssertEqual(TogetherWords.listLabel(for: fourth, position: 3), "Title d, chosen, 3 of 4, press to remove")
  }

  func testALongNameIsReadWholeWhateverTheRowShows() {
    let long = String(repeating: "Orbital Test Flight ", count: 4).trimmingCharacters(in: .whitespaces)
    let video = Build.video("e", short: long)
    XCTAssertEqual(TogetherWords.listLabel(for: video, position: 2), "\(long), chosen, 2 of 4, press to remove")
  }

  func testAnnouncements() {
    XCTAssertEqual(TogetherWords.announcement(chosen: 2), "2 chosen.")
    XCTAssertEqual(TogetherWords.announcement(chosen: 4), "4 chosen.")
    XCTAssertEqual(TogetherWords.fullAnnouncement, "Four is the most.")
  }

  func testTakingTheLastOneOutSaysNoneAreChosen() {
    XCTAssertEqual(TogetherWords.announcement(chosen: 0), "None chosen.")
  }

  func testTheFewSecondsLine() {
    XCTAssertEqual(TogetherWords.apartLine, "Some of these may be a few seconds apart.")
  }

  func testExactFilesAreNotApart() {
    let exact = TogetherFixture.file(liftoffExactAt: TogetherFixture.liftoff)
    XCTAssertFalse(TogetherWords.mayBeApart(files: [exact, exact]))
  }

  func testAFileWithoutDecimalsMayBeApart() {
    let exact = TogetherFixture.file(liftoffExactAt: TogetherFixture.liftoff)
    XCTAssertTrue(TogetherWords.mayBeApart(files: [TogetherFixture.file()]))
    XCTAssertTrue(TogetherWords.mayBeApart(files: [exact, TogetherFixture.file()]))
  }

  func testAFileNotReadYetDoesNotCount() {
    let exact = TogetherFixture.file(liftoffExactAt: TogetherFixture.liftoff)
    XCTAssertFalse(TogetherWords.mayBeApart(files: [nil, exact]))
    XCTAssertFalse(TogetherWords.mayBeApart(files: [nil, nil]))
    XCTAssertFalse(TogetherWords.mayBeApart(files: []))
  }

  func testAFileWithNoLiftoffAtAllIsNotApart() {
    XCTAssertFalse(TogetherWords.mayBeApart(files: [TogetherFixture.file(liftoffAt: nil)]))
  }
}
