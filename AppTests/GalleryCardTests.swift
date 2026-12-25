@testable import AdAstraTV
import SwiftUI
import XCTest

@MainActor
final class GalleryCardTests: XCTestCase {
  private func size(at textSize: DynamicTypeSize) -> CGSize {
    let card = GalleryCards.shown(hasStills: true, isDimmed: false, offersTogether: false)[0]
    let button = GalleryCardButton(card: card, action: {}).environment(\.dynamicTypeSize, textSize)
    return UIHostingController(rootView: button).sizeThatFits(in: CGSize(width: 1920, height: 4000))
  }

  func testTheCardsShownFollowTheStillsTheDimmingAndWhichModesAreOffered() {
    func shown(_ stills: Bool, dimmed: Bool, together: Bool, landing: Bool) -> [GalleryFocus] {
      GalleryCards.shown(hasStills: stills, isDimmed: dimmed, offersTogether: together, offersLanding: landing).map(\.focus)
    }

    XCTAssertEqual(shown(true, dimmed: false, together: false, landing: false), [.allVideos])
    XCTAssertEqual(shown(true, dimmed: false, together: true, landing: false), [.launchTogether, .allVideos])
    XCTAssertEqual(shown(true, dimmed: false, together: true, landing: true), [.launchTogether, .landTogether, .allVideos])
    for (together, landing) in [(false, false), (true, false), (true, true)] {
      XCTAssertTrue(shown(false, dimmed: false, together: together, landing: landing).isEmpty, "a card shows over an empty row")
      XCTAssertTrue(shown(true, dimmed: true, together: together, landing: landing).isEmpty, "a card shows over dimmed stills")
    }
  }

  func testTheModeCardsAreDrawingsInTheAssetCatalogAndAllVideosIsASymbol() {
    let cards = GalleryCards.shown(hasStills: true, isDimmed: false, offersTogether: true, offersLanding: true)

    XCTAssertEqual(cards.map(\.isDrawing), [true, true, false])
    for card in cards.prefix(2) { XCTAssertNotNil(UIImage(named: card.icon), "\(card.icon) is not in the asset catalog") }
    XCTAssertNotNil(UIImage(systemName: cards[2].icon), "\(cards[2].icon) is not a symbol")
  }

  func testTheCardIsSpokenAsItsNameThenItsLineWithTheLineStartingLowerCase() {
    let card = GalleryCard(focus: .allVideos, icon: "x", name: "Name", line: "Line of words", action: .allVideos)

    XCTAssertEqual(card.spoken, "Name, line of words")
  }

  func testTheCardIsTheSameWidthAtEveryTextSizeAndGrowsTallerAtTheLargest() {
    let normal = size(at: .large)
    let largest = size(at: .accessibility5)

    XCTAssertEqual(normal.width, 560, accuracy: 0.5)
    XCTAssertEqual(normal.height, 132, accuracy: 0.5)
    XCTAssertEqual(largest.width, 560, accuracy: 0.5)
    XCTAssertGreaterThanOrEqual(largest.height, 459.5)
    XCTAssertLessThanOrEqual(largest.height, 520)
  }
}
