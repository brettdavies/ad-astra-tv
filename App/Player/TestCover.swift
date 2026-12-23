#if DEBUG
import SwiftUI

@MainActor
final class TestCover: PlayerFeature {
  static var isRequested: Bool { ProcessInfo.processInfo.environment["COVER_AT"] != nil }

  private let context: any PlayerContext
  private let threshold: Double
  private let needsBar: Bool
  private var barVisible = false
  private var isShown = false

  var chrome: PlayerChrome {
    var chrome = PlayerChrome()
    if isShown {
      chrome.cover = AnyView(
        VStack(spacing: 40) {
          Text("Reconnecting")
          Button("Try again") {}.accessibilityIdentifier("coverButton")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black.opacity(0.85)))
    }
    return chrome
  }

  init(context: any PlayerContext) {
    self.context = context
    let environment = ProcessInfo.processInfo.environment
    threshold = environment["COVER_AT"].flatMap(Double.init) ?? .infinity
    needsBar = environment["COVER_WHEN"] == "bar"
  }

  func handle(_ signal: PlayerSignal) {
    switch signal {
    case .transportBar(let visible):
      barVisible = visible
    case .tick where !isShown && context.player.position >= threshold && barVisible == needsBar:
      isShown = true
    default:
      break
    }
  }

  func close() {}
}
#endif
