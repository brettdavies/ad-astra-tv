import SwiftUI
import UIKit

@MainActor
struct MergedChrome {
  var chrome = PlayerChrome()
  var infoOrder: [InfoAction] = []

  init() {}

  init(_ chromes: [PlayerChrome], isLive: Bool) {
    var offered: [InfoAction: @MainActor () -> Void] = [:]
    var overlays: [AnyView] = []
    for part in chromes {
      chrome.contextualActions += part.contextualActions
      chrome.menuItems += part.menuItems
      chrome.infoTabs += part.infoTabs
      offered.merge(part.infoActions) { first, _ in first }
      if let overlay = part.overlay { overlays.append(overlay) }
      if chrome.cover == nil { chrome.cover = part.cover }
      if chrome.subtitle == nil { chrome.subtitle = part.subtitle }
      if chrome.behind == nil { chrome.behind = part.behind }
      chrome.ownsSkips = chrome.ownsSkips || part.ownsSkips
      chrome.hidesBar = chrome.hidesBar || part.hidesBar
    }
    infoOrder = InfoActions.picked(from: offered.keys, isLive: isLive)
    chrome.infoActions = offered.filter { infoOrder.contains($0.key) }
    if !overlays.isEmpty {
      chrome.overlay = AnyView(ZStack { ForEach(overlays.indices, id: \.self) { overlays[$0] } })
    }
  }

  var contextualKey: [ActionKey] { chrome.contextualActions.map(ActionKey.init) }
  var menuKey: [ObjectIdentifier] { chrome.menuItems.map(ObjectIdentifier.init) }
  var tabsKey: [ObjectIdentifier] { chrome.infoTabs.map(ObjectIdentifier.init) }

  @MainActor
  struct ActionKey: Hashable {
    let identifier: UIAction.Identifier
    let title: String

    init(_ action: UIAction) {
      identifier = action.identifier
      title = action.title
    }
  }
}
