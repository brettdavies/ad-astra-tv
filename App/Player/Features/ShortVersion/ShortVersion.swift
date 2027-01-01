import AdAstraCore
import SwiftUI

@MainActor
final class ShortVersion: PlayerFeature {
  static let nameSeconds: Double = 5
  static let hint = "Press left or right to change parts."
  static let hintLimit = 3
  /// For a video opened for the Short Version that plays on without it. The viewer didn't choose to start over, so the
  /// saved place outlasts a short viewing.
  private static let policyWithoutReel = PlacePolicy.after(seconds: MomentsJump.keepSeconds)
  static var announce: @MainActor (String) -> Void = { Announcer.post($0) }

  private let context: any PlayerContext
  let state = ShortVersionState()
  private var offer: ShortVersionOffer
  private var reel: ReelPlayer?
  private var hasNamedAPart = false
  /// Until the reel has begun, or the wait for it is over.
  private var startsByItself: Bool
  /// While the video plays on without the reel and the viewer has not moved in it.
  private var keepsSavedPlace = false
  private var firstFrameAt: Date?
  private var isReady = false
  private var nameTimer = LiveOfferTimer(lifetime: nameSeconds)
  private lazy var overlay = AnyView(ShortVersionOverlay(state: state))

  var chrome: PlayerChrome {
    var chrome = PlayerChrome()
    if let reel {
      chrome.overlay = overlay
      chrome.ownsSkips = true
      chrome.subtitle = subtitle(of: reel)
      chrome.infoActions[.stopShortVersion] = { [weak self] in self?.stop() }
    } else if offer.isOffered {
      chrome.overlay = overlay
      chrome.infoActions[action] = { [weak self] in self?.begin() }
    }
    return chrome
  }

  init(context: any PlayerContext) {
    self.context = context
    offer = ShortVersionOffer(context: context)
    startsByItself = context.options.startsShortVersion
    refreshOffer()
  }

  func handle(_ signal: PlayerSignal) {
    switch signal {
    case let .playback(event) where event == .ready || event == .firstFrame:
      pictureArrived(event)
    case .tick:
      if reel == nil { refreshOffer() }
      if startsByItself { beginIfDue() }
      reel?.tick()
      tickName()
    case .catalog where reel == nil:
      refreshOffer()
    case let .skip(forward):
      reel?.skip(forward: forward)
    case .userMoved:
      if startsByItself || keepsSavedPlace { playOn(saving: .save) }
      reel?.scrub()
    default:
      break
    }
  }

  var isOffered: Bool { reel == nil && offer.isOffered }
  var isRunning: Bool { reel != nil }

  var card: ShortVersionCard? {
    (reel?.reel ?? offer.reel).map { ShortVersionCard(reel: $0, isLive: context.video.isLive, isRunning: reel != nil) }
  }

  func stop() {
    reel?.stop()
  }

  func close() {
    reel?.close()
    reel = nil
    offer.release()
  }

  private var action: InfoAction { context.video.isLive ? .catchUp : .shortVersion }

  private func subtitle(of reel: ReelPlayer) -> String? {
    guard let index = reel.index else { return nil }
    return "\(InfoActions.title(for: action, isLive: context.video.isLive)), \(index + 1) of \(reel.reel.parts.count)"
  }

  private func pictureArrived(_ event: PlaybackEvent) {
    if event == .ready { isReady = true } else { firstFrameAt = firstFrameAt ?? context.services.time.now }
    // The first frame can come before the player is ready, so the reel waits for both.
    guard startsByItself, isReady else { return }
    refreshOffer()
    beginIfDue()
  }

  private func refreshOffer() {
    offer.refresh(player: context.player, catalog: context.services.catalog.state.catalog)
  }

  private func beginIfDue() {
    guard let firstFrameAt else { return }
    if context.services.time.now.timeIntervalSince(firstFrameAt) > StartOffer.window {
      playOnWithoutReel()
    } else {
      begin(byItself: true)
    }
  }

  private func playOnWithoutReel() {
    playOn(saving: Self.policyWithoutReel)
    keepsSavedPlace = true
  }

  private func playOn(saving policy: PlacePolicy) {
    startsByItself = false
    keepsSavedPlace = false
    context.setPlacePolicy(policy)
  }

  func begin(byItself: Bool = false) {
    guard reel == nil, let parts = offer.reel else { return }
    playOn(saving: .never)
    let started = ReelPlayer(
      reel: parts, isLive: context.video.isLive, player: { [unowned self] in context.player },
      time: context.services.time, callbacks: callbacks()
    )
    reel = started
    hasNamedAPart = false
    started.start(plays: !byItself)
  }

  private func callbacks() -> ReelPlayer.Callbacks {
    ReelPlayer.Callbacks(
      hold: { [weak self] in self?.context.holdPlaceSaves($0) },
      cover: { [weak self] in self?.state.black($0) },
      partStarted: { [weak self] in self?.partStarted($0) },
      ended: { [weak self] in self?.ended($0) }
    )
  }

  private func partStarted(_ index: Int) {
    guard let reel else { return }
    let title = reel.reel.parts[index].title
    nameTimer = LiveOfferTimer(lifetime: Self.nameSeconds)
    let hint = hintForThisPart()
    state.show(name: title, hint: hint)
    let place = "\(LaunchWords.spoken(title)), \(index + 1) of \(reel.reel.parts.count)."
    Self.announce([place, hint].compactMap(\.self).joined(separator: " "))
  }

  private func hintForThisPart() -> String? {
    let preferences = context.services.preferences
    guard !hasNamedAPart else { return nil }
    hasNamedAPart = true
    guard preferences.partsHints < Self.hintLimit else { return nil }
    preferences.partsHints += 1
    return Self.hint
  }

  private func ended(_ ending: ReelPlayer.Ending) {
    reel = nil
    state.show(name: nil)
    if ending == .failed, context.options.startsShortVersion {
      playOnWithoutReel()
    } else if let policy = ending.placePolicy {
      context.setPlacePolicy(policy)
    }
    switch ending {
    case .finished: context.request(.leavePlayer(alert: nil))
    case .reachedLive: Self.announce("\(context.video.title), live.")
    default: break
    }
  }

  private func tickName() {
    guard state.name != nil else { return }
    nameTimer.tick(isShowing: true, holdsTimers: AssistiveState.shared.holdsTimers)
    if nameTimer.isOver { state.show(name: nil) }
  }
}
