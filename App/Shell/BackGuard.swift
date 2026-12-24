import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// Decides what a Back press does when it reaches the window, before any view sees it.
enum BackGuardRule {
  /// `controller`: an item inside a view controller other than the window's root (the player, its info panel, an
  /// alert), which answers Back itself. `hosted`: an item of the SwiftUI tree under the root.
  enum Focus { case none, controller, hosted }
  enum Verdict { case pass, absorb, leave }

  /// A controller that holds focus, or an item under a cover, or any item when the player was opened from Multiview,
  /// answers Back itself and gets the press unchanged. Otherwise nothing would take it and the system would send the
  /// app Home: with the bar up the press is only used up, with it down the player closes.
  static func verdict(focus: Focus, barShown: Bool, covered: Bool, fromMultiview: Bool) -> Verdict {
    guard !fromMultiview, focus != .controller else { return .pass }
    if covered, focus != .none { return .pass }
    return barShown ? .absorb : .leave
  }

  /// Walks the focus environments, not the responder chain: a focus item need not be a responder.
  static func focus(of item: (any UIFocusItem)?, root: UIViewController?) -> Focus {
    guard let item else { return .none }
    var environment: (any UIFocusEnvironment)? = item
    while let current = environment {
      if let controller = current as? UIViewController, controller !== root { return .controller }
      environment = current.parentFocusEnvironment
    }
    return .hosted
  }
}

struct BackGuard: UIViewRepresentable {
  let barShown: @MainActor () -> Bool
  let covered: @MainActor () -> Bool
  let fromMultiview: @MainActor () -> Bool
  let leave: @MainActor () -> Void

  func makeUIView(context: Context) -> GuardView { GuardView(recognizer: Recognizer()) }

  func updateUIView(_ view: GuardView, context: Context) {
    view.recognizer.barShown = barShown
    view.recognizer.covered = covered
    view.recognizer.fromMultiview = fromMultiview
    view.recognizer.leave = leave
  }

  @MainActor
  final class GuardView: UIView {
    let recognizer: Recognizer

    init(recognizer: Recognizer) {
      self.recognizer = recognizer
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
    var barShown: @MainActor () -> Bool = { false }
    var covered: @MainActor () -> Bool = { false }
    var fromMultiview: @MainActor () -> Bool = { false }
    var leave: @MainActor () -> Void = {}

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
      let verdict = BackGuardRule.verdict(
        focus: focus(), barShown: barShown(), covered: covered(), fromMultiview: fromMultiview()
      )
      switch verdict {
      case .pass: state = .failed
      case .absorb: state = .began
      case .leave:
        state = .began
        leave()
      }
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent) {
      if state == .began { state = .ended }
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent) {
      if state == .began { state = .cancelled }
    }

    private func focus() -> BackGuardRule.Focus {
      guard let window = view as? UIWindow ?? view?.window else { return .none }
      return BackGuardRule.focus(of: UIFocusSystem.focusSystem(for: window)?.focusedItem, root: window.rootViewController)
    }
  }
}
