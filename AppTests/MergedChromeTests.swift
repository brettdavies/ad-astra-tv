import SwiftUI
import UIKit
import XCTest

@testable import AdAstraTV

@MainActor
final class MergedChromeTests: XCTestCase {
  private func action(_ title: String) -> UIAction {
    UIAction(title: title, identifier: UIAction.Identifier(title)) { _ in }
  }

  func testListsFollowRegistrationOrder() {
    var first = PlayerChrome()
    first.contextualActions = [action("a"), action("b")]
    var second = PlayerChrome()
    second.contextualActions = [action("c")]
    let merged = MergedChrome([first, second], isLive: false)
    XCTAssertEqual(merged.chrome.contextualActions.map(\.title), ["a", "b", "c"])
  }

  func testTheFirstSubtitleWinsOneCoverIsKeptAndAnyFeatureCanOwnSkips() {
    var first = PlayerChrome()
    first.subtitle = "first"
    first.cover = AnyView(Text("one"))
    var second = PlayerChrome()
    second.subtitle = "second"
    second.cover = AnyView(Text("two"))
    second.ownsSkips = true
    let merged = MergedChrome([first, second], isLive: false)
    XCTAssertEqual(merged.chrome.subtitle, "first")
    XCTAssertNotNil(merged.chrome.cover)
    XCTAssertTrue(merged.chrome.ownsSkips)
  }

  func testNoOverlayWhenNoFeatureOffersOne() {
    XCTAssertNil(MergedChrome([PlayerChrome(), PlayerChrome()], isLive: false).chrome.overlay)
    var one = PlayerChrome()
    one.overlay = AnyView(Text("x"))
    XCTAssertNotNil(MergedChrome([PlayerChrome(), one], isLive: false).chrome.overlay)
  }

  func testOnlyThePickedInfoActionsSurvive() {
    let nothing: @MainActor () -> Void = {}
    var one = PlayerChrome()
    one.infoActions = [.fromStart: nothing, .catchUp: nothing]
    var two = PlayerChrome()
    two.infoActions = [.watchLive: nothing]
    let merged = MergedChrome([one, two], isLive: true)
    XCTAssertEqual(merged.infoOrder, [.watchLive, .catchUp])
    XCTAssertEqual(Set(merged.chrome.infoActions.keys), [.watchLive, .catchUp])
  }
}
