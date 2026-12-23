import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

struct PressObserver: UIViewRepresentable {
  let onPress: @MainActor () -> Void

  func makeUIView(context: Context) -> ObserverView {
    ObserverView(onPress: onPress)
  }

  func updateUIView(_ view: ObserverView, context: Context) {
    view.recognizer.onPress = onPress
  }

  @MainActor
  final class ObserverView: UIView {
    let recognizer = PressRecognizer()

    init(onPress: @escaping @MainActor () -> Void) {
      super.init(frame: .zero)
      recognizer.onPress = onPress
      isUserInteractionEnabled = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
      fatalError("init(coder:) is not used")
    }

    override func didMoveToWindow() {
      super.didMoveToWindow()
      recognizer.view?.removeGestureRecognizer(recognizer)
      window?.addGestureRecognizer(recognizer)
    }
  }

  /// Notes a press and fails at once, so the press goes on to whatever would have taken it. Back is left out
  /// because it leaves the app.
  @MainActor
  final class PressRecognizer: UIGestureRecognizer {
    var onPress: (@MainActor () -> Void)?

    init() {
      super.init(target: nil, action: nil)
      cancelsTouchesInView = false
      delaysTouchesBegan = false
      delaysTouchesEnded = false
      let observed: [UIPress.PressType] = [.upArrow, .downArrow, .leftArrow, .rightArrow, .select, .playPause]
      allowedPressTypes = observed.map { NSNumber(value: $0.rawValue) }
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent) {
      onPress?()
      state = .failed
    }
  }
}
