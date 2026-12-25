@testable import AdAstraTV
import SwiftUI
import XCTest

@MainActor
final class GalleryCardTests: XCTestCase {
  private var allVideos: GalleryCard {
    GalleryCards.shown(hasStills: true, isDimmed: false, offersTogether: false)[0]
  }

  private func size(at textSize: DynamicTypeSize) -> CGSize {
    let button = GalleryCardButton(card: allVideos, action: {}).environment(\.dynamicTypeSize, textSize)
    return UIHostingController(rootView: button).sizeThatFits(in: CGSize(width: 1920, height: 4000))
  }

  func testANormalGalleryHasOneCardForAllVideos() {
    let cards = GalleryCards.shown(hasStills: true, isDimmed: false, offersTogether: false)

    XCTAssertEqual(cards.map(\.focus), [.allVideos])
    XCTAssertEqual(cards.map(\.name), ["All Videos"])
    XCTAssertEqual(cards.map(\.icon), ["square.grid.2x2"])
    XCTAssertEqual(cards.map(\.line), ["By rocket, landing site, and year"])
    XCTAssertEqual(cards.map(\.identifier), ["allVideos"])
  }

  func testWithTwoLaunchesLaunchTogetherIsTheFirstCardAndAllVideosIsTheSecond() {
    let cards = GalleryCards.shown(hasStills: true, isDimmed: false, offersTogether: true)

    XCTAssertEqual(cards.map(\.focus), [.launchTogether, .allVideos])
    XCTAssertEqual(cards.map(\.identifier), ["launchTogether", "allVideos"])
  }

  func testWithBothModesThereAreThreeCardsAndLandTogetherIsInTheMiddle() {
    let cards = GalleryCards.shown(hasStills: true, isDimmed: false, offersTogether: true, offersLanding: true)

    XCTAssertEqual(cards.map(\.focus), [.launchTogether, .landTogether, .allVideos])
    XCTAssertEqual(cards.map(\.identifier), ["launchTogether", "landTogether", "allVideos"])
    XCTAssertEqual(cards[1].name, "Land Together")
    XCTAssertEqual(cards[1].line, "2 to 4 launches, landing at once")
    XCTAssertEqual(cards[1].spoken, "Land Together, 2 to 4 launches, landing at once")
    guard case .landTogether = cards[1].action else { return XCTFail("the card does not ask for the page") }
  }

  func testBothModeIconsAreDrawingsThatLoad() {
    let cards = GalleryCards.shown(hasStills: true, isDimmed: false, offersTogether: true, offersLanding: true)

    XCTAssertEqual(cards.map(\.isDrawing), [true, true, false])
    for card in cards.prefix(2) { XCTAssertNotNil(UIImage(named: card.icon), "\(card.icon) is not in the asset catalog") }
    XCTAssertEqual(cards.map(\.icon), ["LaunchTogether", "LandTogether", "square.grid.2x2"])
  }

  func testNoLandCardWithoutLaunchesThatShareAKindAndNoneWhileDimmedOrEmpty() {
    XCTAssertEqual(
      GalleryCards.shown(hasStills: true, isDimmed: false, offersTogether: true).map(\.name),
      ["Launch Together", "All Videos"]
    )
    XCTAssertTrue(GalleryCards.shown(hasStills: true, isDimmed: true, offersTogether: true, offersLanding: true).isEmpty)
    XCTAssertTrue(GalleryCards.shown(hasStills: false, isDimmed: false, offersTogether: true, offersLanding: true).isEmpty)
  }

  func testAnEmptyOrDimmedGalleryHasNoLaunchTogetherCardEither() {
    XCTAssertTrue(GalleryCards.shown(hasStills: false, isDimmed: false, offersTogether: true).isEmpty)
    XCTAssertTrue(GalleryCards.shown(hasStills: true, isDimmed: true, offersTogether: true).isEmpty)
  }

  func testAnEmptyRowHasNoCards() {
    XCTAssertTrue(GalleryCards.shown(hasStills: false, isDimmed: false, offersTogether: false).isEmpty)
  }

  func testADimmedGalleryHasNoCards() {
    XCTAssertTrue(GalleryCards.shown(hasStills: true, isDimmed: true, offersTogether: false).isEmpty)
    XCTAssertTrue(GalleryCards.shown(hasStills: false, isDimmed: true, offersTogether: false).isEmpty)
  }

  func testTheCardOpensAllVideos() {
    guard case .allVideos = allVideos.action else { return XCTFail("the card does not ask for All Videos") }
  }

  func testTheCardIsSpokenAsItsNameThenItsLine() {
    XCTAssertEqual(allVideos.spoken, "All Videos, by rocket, landing site, and year")
  }

  func testALineThatStartsWithANumberIsSpokenAsWritten() {
    let card = GalleryCard(
      focus: .allVideos, icon: "x", name: "Launch Together", line: "2 to 4 launches, lifting off at once",
      action: .allVideos
    )

    XCTAssertEqual(card.spoken, "Launch Together, 2 to 4 launches, lifting off at once")
  }

  func testTheCardIsFiveSixtyByOneThirtyTwoAtTheDefaultTextSize() {
    let size = size(at: .large)

    XCTAssertEqual(size.width, 560, accuracy: 0.5)
    XCTAssertEqual(size.height, 132, accuracy: 0.5)
  }

  func testTheCardGrowsToAboutFourSixtyAtTheLargestTextSize() {
    let size = size(at: .accessibility5)

    XCTAssertEqual(size.width, 560, accuracy: 0.5)
    XCTAssertGreaterThanOrEqual(size.height, 459.5)
    XCTAssertLessThanOrEqual(size.height, 520)
  }
}
