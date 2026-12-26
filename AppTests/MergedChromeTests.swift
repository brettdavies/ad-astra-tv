@testable import AdAstraTV
import SwiftUI
import UIKit
import XCTest

@MainActor
final class MergedChromeTests: XCTestCase {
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

  /// SwiftUI calls these closures from its drawing thread, where a run-time isolation check would end the app.
  func testTheOverlaysCanBeBuiltOffTheMainThread() async throws {
    var part = PlayerChrome()
    part.overlay = AnyView(Text("x"))
    let overlay = try XCTUnwrap(MergedChrome([part], isLive: false).chrome.overlay)
    let loop = try XCTUnwrap(Self.loop(in: overlay), "the overlays are no longer built by a loop")
    nonisolated(unsafe) let build = loop.content
    let ranOffMain = await withCheckedContinuation { done in
      DispatchQueue.global().async {
        _ = build(0)
        done.resume(returning: !Thread.isMainThread)
      }
    }
    XCTAssertTrue(ranOffMain)
  }

  private static func loop(in value: Any) -> ForEach<Range<Int>, Int, AnyView>? {
    if let found = value as? ForEach<Range<Int>, Int, AnyView> { return found }
    return Mirror(reflecting: value).children.lazy.compactMap { loop(in: $0.value) }.first
  }
}
