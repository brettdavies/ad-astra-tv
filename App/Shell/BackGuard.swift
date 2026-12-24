import AVKit
import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// Decides what a Back press does when it reaches the window, before any view sees it.
enum BackGuardRule {
  enum Focus { case none, inPlayer, outside }
  enum Verdict { case pass, absorb, leave }

  /// With focus in the player, or something else on screen that answers Back, the press goes on unchanged. Otherwise
  /// nothing would take it and the system would send the app Home: a shown bar only hides, a hidden one leaves the
  /// player.
  static func verdict(focus: Focus, barShown: Bool, blocked: Bool) -> Verdict {
    guard focus != .inPlayer, !blocked else { return .pass }
    return barShown ? .absorb : .leave
  }
}

struct BackGuard: UIViewRepresentable {
  let barShown: @MainActor () -> Bool
  let blocked: @MainActor () -> Bool
  let leave: @MainActor () -> Void

  func makeUIView(context: Context) -> GuardView { GuardView(recognizer: Recognizer()) }

  func updateUIView(_ view: GuardView, context: Context) {
    view.recognizer.barShown = barShown
    view.recognizer.blocked = blocked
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
    var blocked: @MainActor () -> Bool = { false }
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
      let covered = view?.window?.rootViewController?.presentedViewController != nil
      let verdict = BackGuardRule.verdict(focus: focus(), barShown: barShown(), blocked: covered || blocked())
      switch verdict {
      case .pass: state = .failed
      case .absorb: state = .began
      case .leave:
        leave()
        state = .began
      }
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent) {
      if state == .began { state = .ended }
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent) {
      if state == .began { state = .cancelled }
    }

    private func focus() -> BackGuardRule.Focus {
      guard let window = view as? UIWindow ?? view?.window,
            let item = UIFocusSystem.focusSystem(for: window)?.focusedItem
      else { return .none }
      var responder = item as? UIResponder
      while let current = responder {
        if current is AVPlayerViewController { return .inPlayer }
        responder = current.next
      }
      return .outside
    }
  }
}
