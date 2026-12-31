import UIKit

extension UIView {
  /// Tells `target` of each press of Down and Up on the ring.
  func addPagingArrows(target: Any?, action: Selector) {
    for forward in [true, false] {
      addGestureRecognizer(ArrowRecognizer(forward: forward, target: target, action: action))
    }
  }
}

/// A press of Down or Up on the ring, seen from its start to its release.
final class ArrowRecognizer: UILongPressGestureRecognizer {
  let forward: Bool

  init(forward: Bool, target: Any?, action: Selector?) {
    self.forward = forward
    super.init(target: target, action: action)
    minimumPressDuration = 0
    allowedTouchTypes = []
    allowedPressTypes = [NSNumber(value: (forward ? UIPress.PressType.downArrow : .upArrow).rawValue)]
  }
}
