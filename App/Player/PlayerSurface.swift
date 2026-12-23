import AVKit

@MainActor protocol PlayerSurface: AnyObject {
  var contextualActions: [UIAction] { get set }
  var infoViewActions: [UIAction]! { get set }
  var customInfoViewControllers: [UIViewController] { get set }
  var transportBarCustomMenuItems: [UIMenuElement] { get set }
  var ownsSkips: Bool { get set }
}

extension AVPlayerViewController: PlayerSurface {
  var ownsSkips: Bool {
    get { skippingBehavior == .skipItem }
    set {
      skippingBehavior = newValue ? .skipItem : .default
      isSkipForwardEnabled = newValue
      isSkipBackwardEnabled = newValue
    }
  }
}
