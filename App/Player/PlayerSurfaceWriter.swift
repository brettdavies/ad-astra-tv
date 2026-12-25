import UIKit

@MainActor
final class PlayerSurfaceWriter {
  private struct AppliedChrome {
    var contextual: [MergedChrome.ActionKey] = []
    var info: [InfoAction] = []
    var tabs: [ObjectIdentifier] = []
    var menu: [ObjectIdentifier] = []
    var ownsSkips = false
  }

  private weak var surface: (any PlayerSurface)?
  private var applied = AppliedChrome()
  private var infoHandlers: [InfoAction: @MainActor () -> Void] = [:]
  private let isLive: Bool

  var hasContextualActions: Bool { !applied.contextual.isEmpty }
  var isPanelOpen: Bool { surface?.isInfoPanelOpen ?? false }
  #if DEBUG
  var contextualActionCount: Int { applied.contextual.count }
  #endif

  init(isLive: Bool) {
    self.isLive = isLive
  }

  func attach(_ surface: any PlayerSurface) {
    self.surface = surface
    applied = AppliedChrome()
  }

  func detach() {
    surface = nil
  }

  func closePanel() {
    surface?.closeInfoPanel(animated: true)
  }

  func clearContextualActions() {
    applied.contextual = []
    UIView.performWithoutAnimation { surface?.contextualActions = [] }
  }

  func apply(_ merged: MergedChrome, refresh: @escaping @MainActor () -> Void) {
    infoHandlers.merge(merged.chrome.infoActions) { _, new in new }
    guard let surface else { return }
    if merged.contextualKey != applied.contextual {
      applied.contextual = merged.contextualKey
      surface.contextualActions = merged.chrome.contextualActions.map { contextualAction($0, refresh: refresh) }
    }
    if merged.infoOrder != applied.info {
      applied.info = merged.infoOrder
      surface.infoViewActions = merged.infoOrder.isEmpty ? nil : merged.infoOrder.map(infoAction)
    }
    if merged.tabsKey != applied.tabs, !surface.isInfoPanelOpen {
      applied.tabs = merged.tabsKey
      surface.customInfoViewControllers = merged.chrome.infoTabs
    }
    if merged.menuKey != applied.menu {
      applied.menu = merged.menuKey
      surface.transportBarCustomMenuItems = merged.chrome.menuItems
    }
    if merged.chrome.ownsSkips != applied.ownsSkips {
      applied.ownsSkips = merged.chrome.ownsSkips
      surface.ownsSkips = merged.chrome.ownsSkips
    }
  }

  private func contextualAction(_ action: UIAction, refresh: @escaping @MainActor () -> Void) -> UIAction {
    UIAction(title: action.title, image: action.image, identifier: action.identifier) { _ in
      action.performWithSender(nil, target: nil)
      refresh()
    }
  }

  private func infoAction(_ action: InfoAction) -> UIAction {
    UIAction(
      title: InfoActions.title(for: action, isLive: isLive),
      identifier: UIAction.Identifier("info.\(action)")
    ) { [weak self] _ in
      guard let self else { return }
      let replacesPlayer = action == .watchLive && !isLive
      surface?.closeInfoPanel(animated: !replacesPlayer)
      infoHandlers[action]?()
    }
  }
}
