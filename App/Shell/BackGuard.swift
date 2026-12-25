import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// Decides what a Back press does when it reaches the window, before any view sees it.
enum BackGuardRule {
  /// `controller`: an item inside a view controller other than the window's root (the player, its info panel, an
  /// alert), which answers Back itself. `hosted`: an item of the SwiftUI tree under the root.
  enum Focus { case none, controller, hosted }
  enum Verdict { case pass, absorb, leave }

  /// A player opened from Multiview always gets the press unchanged, because its own handler returns to the split
  /// screen. An item of a view controller other than the window's root (the player, its info panel, an alert) answers
  /// Back itself and gets it unchanged. While the opening picture shows, nothing else would take the press, so the
  /// player closes and the app goes back to where it was opened from. An item under a cover answers Back itself too.
  /// Otherwise nothing would take it and the system would send the app Home: with the bar up the press is only used up,
  /// with it down the player closes.
  static func verdict(
    focus: Focus, barShown: Bool, covered: Bool, fromMultiview: Bool, pictureShown: Bool
  ) -> Verdict {
    guard !fromMultiview, focus != .controller else { return .pass }
    if pictureShown { return .leave }
    if covered, focus != .none { return .pass }
    return barShown ? .absorb : .leave
  }

  /// Walks the focus environments, not the responder chain: a focus item need not be a responder.
  @MainActor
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
  let player: PlayerModel
  let pictureShown: @MainActor () -> Bool

  func makeUIView(context: Context) -> GuardView { GuardView(recognizer: Recognizer(player: player)) }

  func updateUIView(_ view: GuardView, context: Context) {
    view.recognizer.player = player
    view.recognizer.pictureShown = pictureShown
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
    var player: PlayerModel
    var pictureShown: @MainActor () -> Bool = { false }

    init(player: PlayerModel) {
      self.player = player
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
        focus: focus(), barShown: player.transportBarVisible, covered: player.cover != nil,
        fromMultiview: player.isLent, pictureShown: pictureShown()
      )
      switch verdict {
      case .pass: state = .failed
      case .absorb: state = .began
      case .leave:
        state = .began
        player.backPressed()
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
