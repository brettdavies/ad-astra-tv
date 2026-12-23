#if DEBUG
import UIKit

@MainActor
final class TestActions: PlayerFeature {
  static var isRequested: Bool { ProcessInfo.processInfo.environment["ACTIONS_AT"] != nil }

  private let context: any PlayerContext
  private let threshold: Double
  private var isOffered = false
  private var isDismissed = false

  var chrome: PlayerChrome {
    var chrome = PlayerChrome()
    if isOffered, !isDismissed {
      chrome.contextualActions = [
        UIAction(title: "Watch from the start", identifier: UIAction.Identifier("test.start")) { _ in },
      ]
    }
    return chrome
  }

  init(context: any PlayerContext) {
    self.context = context
    threshold = ProcessInfo.processInfo.environment["ACTIONS_AT"].flatMap(Double.init) ?? .infinity
  }

  func handle(_ signal: PlayerSignal) {
    switch signal {
    case .tick where !isOffered && context.player.position >= threshold:
      isOffered = true
    case .actionsDismissed:
      isDismissed = true
    default:
      break
    }
  }

  func close() {}
}
#endif
