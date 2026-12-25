import AVKit

@MainActor protocol PlayerSurface: AnyObject {
  var contextualActions: [UIAction] { get set }
  var infoViewActions: [UIAction]! { get set }
  var customInfoViewControllers: [UIViewController] { get set }
  var transportBarCustomMenuItems: [UIMenuElement] { get set }
  var ownsSkips: Bool { get set }
  var isInfoPanelOpen: Bool { get }
  func closeInfoPanel(animated: Bool)
}

extension AVPlayerViewController: PlayerSurface {
  var isInfoPanelOpen: Bool { presentedViewController != nil }

  func closeInfoPanel(animated: Bool) {
    presentedViewController?.dismiss(animated: animated)
  }

  var ownsSkips: Bool {
    get { skippingBehavior == .skipItem }
    set {
      skippingBehavior = newValue ? .skipItem : .default
      isSkipForwardEnabled = newValue
      isSkipBackwardEnabled = newValue
    }
  }
}
