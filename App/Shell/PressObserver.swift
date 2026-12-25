import SwiftUI
import UIKit.UIGestureRecognizerSubclass

struct PressObserver: UIViewRepresentable {
  /// Back is left out because it leaves the app.
  static let allWatched: [UIPress.PressType] = [.upArrow, .downArrow, .leftArrow, .rightArrow, .select, .playPause]

  var countsFocusMoves = false
  var pressTypes = allWatched
  let onPress: @MainActor () -> Void

  /// A move the viewer makes has a heading; the app's own focus changes have none.
  static func countsAsActing(_ heading: UIFocusHeading) -> Bool { !heading.isEmpty }

  nonisolated static func heading(in note: Notification) -> UIFocusHeading {
    let key = MainActor.assumeIsolated { UIFocusSystem.focusUpdateContextUserInfoKey }
    let context = note.userInfo?[key] as? UIFocusUpdateContext
    return MainActor.assumeIsolated { context?.focusHeading ?? [] }
  }

  func makeUIView(context: Context) -> ObserverView {
    ObserverView(onPress: onPress, countsFocusMoves: countsFocusMoves, pressTypes: pressTypes)
  }

  func updateUIView(_ view: ObserverView, context: Context) {
    view.recognizer.onPress = onPress
  }

  @MainActor
  final class ObserverView: UIView {
    let recognizer: PressRecognizer
    private let countsFocusMoves: Bool
    private let headingOf: @Sendable (Notification) -> UIFocusHeading
    private var focusObserver: (any NSObjectProtocol)?

    init(
      onPress: @escaping @MainActor () -> Void, countsFocusMoves: Bool, pressTypes: [UIPress.PressType] = PressObserver.allWatched,
      headingOf: @escaping @Sendable (Notification) -> UIFocusHeading = PressObserver.heading
    ) {
      recognizer = PressRecognizer(pressTypes: pressTypes)
      self.countsFocusMoves = countsFocusMoves
      self.headingOf = headingOf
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
      if countsFocusMoves { watchFocus() }
    }

    private func watchFocus() {
      if let focusObserver { NotificationCenter.default.removeObserver(focusObserver) }
      focusObserver = nil
      guard window != nil else { return }
      let headingOf = headingOf
      focusObserver = NotificationCenter.default.addObserver(
        forName: UIFocusSystem.didUpdateNotification, object: nil, queue: .main
      ) { [weak self] note in
        let heading = headingOf(note)
        MainActor.assumeIsolated {
          if PressObserver.countsAsActing(heading) { self?.recognizer.onPress?() }
        }
      }
    }
  }

  /// Notes a press and fails at once, so the press goes on to whatever would have taken it.
  @MainActor
  final class PressRecognizer: UIGestureRecognizer {
    var onPress: (@MainActor () -> Void)?

    init(pressTypes: [UIPress.PressType]) {
      super.init(target: nil, action: nil)
      cancelsTouchesInView = false
      delaysTouchesBegan = false
      delaysTouchesEnded = false
      allowedPressTypes = pressTypes.map { NSNumber(value: $0.rawValue) }
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent) {
      onPress?()
      state = .failed
    }
  }
}
