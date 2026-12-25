import AdAstraCore
import Observation
import SwiftUI

@MainActor @Observable
final class ReturnLabelState {
  private(set) var isShown = false

  func show(_ shown: Bool) {
    if shown != isShown { isShown = shown }
  }
}

/// Names Back on a picture that went full screen from Multiview, for the first seconds it is in plain view. Apple's
/// bar comes up on its own as the picture opens, so the label waits for that bar to come and go, or for a second
/// with a picture and no bar.
@MainActor
final class MultiviewReturnLabel: PlayerFeature {
  static let seconds: Double = 8
  static var announce: @MainActor (String) -> Void = { Announcer.post($0) }
  static var holdsTimers: @MainActor () -> Bool = { AssistiveState.shared.holdsTimers }

  let state = ReturnLabelState()
  private let context: any PlayerContext
  private var timer = LiveOfferTimer(lifetime: seconds)
  private var hasPicture: Bool
  private var isWaitingForBar = true
  private var barVisible = false
  private var isCovered = false
  private lazy var overlay = AnyView(ReturnLabelView(state: state, short: context.feature(ShortVersion.self)?.state))

  var chrome: PlayerChrome {
    var chrome = PlayerChrome()
    if context.fromMultiview { chrome.overlay = overlay }
    return chrome
  }

  init(context: any PlayerContext) {
    self.context = context
    hasPicture = context.player.state == .playing
    guard context.fromMultiview else { return }
    Self.announce(ControlRules.pressBackForMultiview)
    update()
  }

  func handle(_ signal: PlayerSignal) {
    guard context.fromMultiview else { return }
    switch signal {
    case .playback(.firstFrame), .playback(.state(.playing)):
      hasPicture = true
    case let .transportBar(visible):
      barVisible = visible
      if visible {
        isWaitingForBar = false
        timer = LiveOfferTimer(lifetime: Self.seconds)
      }
    case let .covered(covered):
      isCovered = covered
    case .tick:
      timer.tick(isShowing: state.isShown, holdsTimers: Self.holdsTimers())
      if hasPicture { isWaitingForBar = false }
    default:
      break
    }
    update()
  }

  func close() {}

  private func update() {
    state.show(hasPicture && !isWaitingForBar && !barVisible && !isCovered && !timer.isOver)
  }
}

private struct ReturnLabelView: View {
  let state: ReturnLabelState
  let short: ShortVersionState?
  @ScaledMetric(relativeTo: .body) private var height = 52
  private let assistive = AssistiveState.shared

  private var isVisible: Bool { state.isShown && short?.isBlack != true }

  var body: some View {
    ZStack(alignment: .topLeading) {
      Color.clear
      if isVisible {
        RemoteLabelView(label: .multiview)
          .padding(.horizontal, 28)
          .frame(height: height)
          .glassSurface(in: Capsule())
          .padding(.leading, 80)
          .padding(.top, 60)
          .transition(.opacity)
      }
    }
    .ignoresSafeArea()
    .animation(.easeOut(duration: assistive.reduceMotion ? 0.12 : 0.25), value: isVisible)
    .assistiveSettings()
    #if DEBUG
    .overlay(alignment: .topLeading) {
      Color.clear
        .frame(width: 1, height: 1)
        .accessibilityElement()
        .accessibilityIdentifier("multiviewLabel")
        .accessibilityValue(isVisible ? "shown" : "hidden")
    }
    #endif
  }
}
