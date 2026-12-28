import AdAstraCore
import Observation
import SwiftUI

@MainActor @Observable
final class MomentsLabelState {
  fileprivate(set) var isShown = false
}

/// Names the press that opens Moments, once the opening offer has left or none is coming, on the first launches watched.
@MainActor
final class MomentsLabel: PlayerFeature {
  static let seconds: Double = 5
  static let limit = 3
  static var holdsTimers: @MainActor () -> Bool = { AssistiveState.shared.holdsTimers }

  let state = MomentsLabelState()
  private let context: any PlayerContext
  private let isWanted: Bool
  private var isSpent: Bool
  private var timer = LiveOfferTimer(lifetime: seconds)
  private var hasPicture = false
  private var isSettled = false
  private var barVisible = false
  private var isCovered = false
  private lazy var overlay = AnyView(MomentsLabelView(state: state))

  var chrome: PlayerChrome {
    var chrome = PlayerChrome()
    if isWanted { chrome.overlay = overlay }
    return chrome
  }

  init(context: any PlayerContext) {
    self.context = context
    let video = context.video
    isWanted = video.kind == .broadcast && video.launchID != nil && !context.fromMultiview
      && context.services.preferences.momentsLabels < Self.limit
    isSpent = !isWanted
  }

  func handle(_ signal: PlayerSignal) {
    guard !isSpent else { return }
    switch signal {
    case .playback(.firstFrame): hasPicture = true
    case let .transportBar(visible): barVisible = visible
    case let .covered(covered): isCovered = covered
    default: break
    }
    if context.isPanelOpen || context.feature(ShortVersion.self)?.isRunning == true { return leave() }
    if state.isShown, barVisible || isCovered { return leave() }
    if case .tick = signal { tick() }
  }

  func close() { leave() }

  func leave() {
    isSpent = true
    if state.isShown { state.isShown = false }
  }

  private func tick() {
    if state.isShown {
      timer.tick(isShowing: true, holdsTimers: Self.holdsTimers())
      if timer.isOver { leave() }
      return
    }
    guard hasPicture else { return }
    // Apple's bar comes up by itself just after the first picture.
    guard isSettled else {
      isSettled = true
      return
    }
    showIfClear()
  }

  private func showIfClear() {
    guard !barVisible, !isCovered, context.player.state == .playing,
          context.feature(StartOffer.self)?.isOver != false, context.feature(LiveOffer.self)?.isOver != false
    else { return }
    // Moments that arrive later, as on a launch that has yet to lift off, get no label in the middle of the picture.
    guard let moments = context.feature(MomentsTab.self), moments.mayOffer else { return leave() }
    guard moments.isOffered else { return }
    context.services.preferences.momentsLabels += 1
    state.isShown = true
  }
}

private struct MomentsLabelView: View {
  let state: MomentsLabelState
  private let assistive = AssistiveState.shared

  var body: some View {
    ZStack(alignment: .bottom) {
      Color.clear
      if state.isShown {
        RemoteLabelCapsule(label: .moments)
          .padding(.bottom, 60)
          .transition(.asymmetric(insertion: .opacity, removal: .identity))
      }
    }
    .ignoresSafeArea()
    .animation(.easeOut(duration: assistive.reduceMotion ? ReducedMotion.duration : 0.25), value: state.isShown)
    .assistiveSettings()
    #if DEBUG
    .overlay(alignment: .topLeading) {
      DebugReadout(identifier: "momentsLabel", value: state.isShown ? "shown" : "hidden")
    }
    #endif
  }
}
