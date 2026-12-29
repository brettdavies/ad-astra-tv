import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import SwiftUI
import XCTest

@MainActor
final class TroubleNoticeViewTests: XCTestCase {
  private let offline = TroubleNotice(title: "Offline", message: nil, button: .tryAgain, afterFailedTry: "Still offline.")
  private let unavailable = TroubleNotice(title: "Down", message: nil, button: .tryAgain, afterFailedTry: "Still down.")
  private let ended = TroubleNotice(title: "Over", message: nil, button: .tryAgain)

  /// SwiftUI builds its accessibility elements, the way to press a button here, only while automation is on.
  private func setAutomation(_ isOn: Bool) throws {
    let library = try XCTUnwrap(dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW))
    let set = try XCTUnwrap(dlsym(library, "_AXSSetAutomationEnabled"))
    unsafeBitCast(set, to: (@convention(c) (Int32) -> Void).self)(isOn ? 1 : 0)
  }

  private func elements(under element: NSObject) -> [NSObject] {
    let children = (element.accessibilityElements as? [NSObject] ?? []) + ((element as? UIView)?.subviews ?? [])
    return [element] + children.flatMap(elements)
  }

  func testAFailedTryIsToldOnlyForTheTroubleThatWasTried() async throws {
    try setAutomation(true)
    defer { try? setAutomation(false) }
    let host = UIHostingController(rootView: TroubleNoticeView(notice: offline) { _ in })
    let window = try UIWindow(windowScene: XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene))
    window.rootViewController = host
    window.isHidden = false
    func says(_ words: String) -> Bool { elements(under: host.view).contains { $0.accessibilityLabel == words } }
    func show(_ notice: TroubleNotice) async {
      host.rootView = TroubleNoticeView(notice: notice) { _ in }
      let isShown = await waitUntil { says(notice.title) }
      XCTAssertTrue(isShown, "\(notice.title) is not on screen")
      await settle()
    }
    await show(offline)
    XCTAssertFalse(says("Still offline."))
    let button = try XCTUnwrap(elements(under: host.view).first { $0.accessibilityLabel == "Try Again" })
    XCTAssertTrue(button.accessibilityActivate())
    let isTold = await waitUntil { says("Still offline.") }
    XCTAssertTrue(isTold, "nothing says the try failed")

    await show(unavailable)
    XCTAssertFalse(says("Still down."), "a trouble that was never tried says a try failed")
    await show(offline)
    XCTAssertFalse(says("Still offline."), "the next offline spell starts with the last one's failed try")

    XCTAssertTrue(button.accessibilityActivate())
    let isToldAgain = await waitUntil { says("Still offline.") }
    XCTAssertTrue(isToldAgain, "nothing says the second try failed")
    await show(ended)
    await show(offline)
    XCTAssertFalse(says("Still offline."), "the failed try outlived its trouble")
  }

  func testAPageDropsWatchLiveWhenTheListIsTooOldToTrust() async throws {
    try setAutomation(true)
    defer { try? setAutomation(false) }
    let pages: [(name: String, view: (AppModel) -> AnyView)] = [
      ("settings", { AnyView(SettingsNotice(model: $0)) }),
      ("mission", { AnyView(MissionScreen(model: $0, place: MissionPlace(video: .recorded, from: .gallery))) }),
    ]
    for page in pages {
      let fixture = try AppFixture(test: self)
      fixture.serve(ManifestFeed.data([ManifestFeed.live("now")]))
      fixture.model.start()
      _ = await waitUntil { fixture.catalogIsFresh }
      fixture.fetcher.reply(.hang)
      let host = UIHostingController(rootView: page.view(fixture.model))
      let window = try UIWindow(windowScene: XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene))
      window.rootViewController = host
      window.isHidden = false
      func offersLive() -> Bool { elements(under: host.view).contains { $0.accessibilityLabel == "Watch Live, Title now" } }
      let isShown = await waitUntil { offersLive() }
      XCTAssertTrue(isShown, "\(page.name) shows no Watch Live")
      await settle()
      await fixture.advance(by: 600)
      let isGone = await waitUntil { !offersLive() }
      XCTAssertTrue(isGone, "\(page.name) still offers an old livestream")
      window.isHidden = true
    }
  }
}
