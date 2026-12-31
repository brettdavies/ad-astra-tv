import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// Answers a Back press that no view hears. A press starts at the window while a menu closes, whose item keeps focus but
/// has already left the view tree, and while nothing has focus. The system would then send the app Home.
struct WindowBack: UIViewRepresentable {
  let action: (() -> Void)?

  func makeUIView(context: Context) -> BackView { BackView() }

  func updateUIView(_ view: BackView, context: Context) { view.recognizer.action = action }

  @MainActor
  final class BackView: UIView {
    let recognizer = Recognizer()

    init() {
      super.init(frame: .zero)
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

  @MainActor
  final class Recognizer: UIGestureRecognizer {
    var action: (() -> Void)?

    init() {
      super.init(target: nil, action: nil)
      // Only a cancelled press stays away from the system's Home handler; one that is let through goes Home.
      cancelsTouchesInView = true
      delaysTouchesBegan = false
      delaysTouchesEnded = false
      allowedPressTypes = [NSNumber(value: UIPress.PressType.menu.rawValue)]
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent) {
      guard state == .possible else { return }
      guard let action, presses.first?.responder is UIWindow else { return state = .failed }
      action()
      state = .began
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent) {
      if state == .began { state = .ended }
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent) {
      if state == .began { state = .cancelled }
    }
  }
}
