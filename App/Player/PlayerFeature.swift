import AdAstraCore
import SwiftUI
import UIKit

enum PlayerSignal: Sendable {
  case playback(PlaybackEvent), catalog(CatalogEvent), tick
  case transportBar(visible: Bool), userMoved(to: Double), skip(forward: Bool)
  case covered(Bool)
  case actionsDismissed, backHidesBar, selectPressed
  case background, foreground
}

@MainActor protocol PlayerContext: AnyObject {
  var video: Video { get }
  var player: any PlayerControlling { get }
  var services: AppServices { get }
  var fromMultiview: Bool { get }
  var options: WatchOptions { get }
  var isPanelOpen: Bool { get }
  func makePlayer() -> any PlayerControlling
  func swapPlayer(to new: any PlayerControlling)
  func request(_ request: AppRequest)
  func setPlacePolicy(_ policy: PlacePolicy)
  func holdPlaceSaves(_ held: Bool)
  func feature<F: PlayerFeature>(_ type: F.Type) -> F?
}

enum InfoAction: Hashable { case watchLive, catchUp, shortVersion, stopShortVersion, fromStart }

struct PlayerChrome {
  var contextualActions: [UIAction] = []
  var backHold: PressHold?
  // Compared by instance, so a feature that builds new ones on every read has them reassigned each second.
  var menuItems: [UIMenuElement] = []
  var infoActions: [InfoAction: @MainActor () -> Void] = [:]
  var infoTabs: [UIViewController] = []
  var overlay: AnyView?
  // A cover hides the bar while it is up, so a feature must not show one only while the bar is visible.
  var cover: AnyView?
  var subtitle: String?
  var behind: String?
  var ownsSkips = false
  var hidesBar = false
}

@MainActor protocol PlayerFeature: AnyObject {
  var chrome: PlayerChrome { get }
  init(context: any PlayerContext)
  func handle(_ signal: PlayerSignal)
  func close()
}
