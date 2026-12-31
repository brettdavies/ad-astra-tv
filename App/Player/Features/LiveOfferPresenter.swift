import AdAstraCore
import UIKit

@MainActor
final class LiveOfferPresenter {
  static let lateSelectSeconds: Double = 1
  static var announce: @MainActor (String) -> Void = { Announcer.post($0) }
  static var holdsTimers: @MainActor () -> Bool = { AssistiveState.shared.holdsTimers }

  let title = OfferTitleState()

  private let lifetime: Double
  private var actions: [UIAction]
  private var timer: LiveOfferTimer
  private var announcement = ""
  private var hasAnnounced = false
  private var barVisible = false
  private var isPanelOpen = false
  private var actionsAreFixed = false
  private var leftAt: Date?
  private var selectedAt: Date?
  fileprivate private(set) var backHold: PressHold?
  private(set) var isOpen = false
  private(set) var isShowing = false

  fileprivate var contextualActions: [UIAction] { isShowing ? actions : [] }

  init(lifetime: Double, actions: [UIAction]) {
    self.lifetime = lifetime
    self.actions = actions
    title.buttonCount = actions.count
    timer = LiveOfferTimer(lifetime: lifetime)
  }

  func open(title words: String, showsLiveBadge: Bool, announcement: String) {
    title.title = words
    title.showsLiveBadge = showsLiveBadge
    self.announcement = announcement
    hasAnnounced = false
    actionsAreFixed = false
    leftAt = nil
    selectedAt = nil
    timer = LiveOfferTimer(lifetime: lifetime)
    isOpen = true
  }

  /// The buttons may change until the first tick that finds the offer showing; after that they stay as they are.
  func setActions(_ new: @autoclosure () -> [UIAction]) {
    guard !actionsAreFixed else { return }
    actions = new()
    if title.buttonCount != actions.count { title.buttonCount = actions.count }
  }

  func handle(_ signal: PlayerSignal, context: any PlayerContext) {
    let isPlaying = context.player.state == .playing
    isPanelOpen = context.isPanelOpen
    let now = context.services.time.now
    switch signal {
    case let .transportBar(visible):
      barVisible = visible
      update(isPlaying: isPlaying)
    case .tick:
      tick(isPlaying: isPlaying, holdsTimers: Self.holdsTimers(), now: now)
    case let .playback(.state(state)):
      update(isPlaying: isPlaying)
      if state == .paused { resumeIfSelectedLate(context.player, now: now) }
    case .actionsDismissed:
      if isShowing { close() }
    case .selectPressed:
      noteSelect(isPlaying: isPlaying, now: now)
    default:
      break
    }
  }

  func update(isPlaying: Bool) {
    let shows = isOpen && isPlaying && !barVisible && !isPanelOpen
    if shows, !hasAnnounced {
      hasAnnounced = true
      Self.announce(announcement)
    }
    guard shows != isShowing else { return }
    isShowing = shows
    title.isVisible = shows
  }

  func tick(isPlaying: Bool, holdsTimers: Bool, now: Date) {
    timer.tick(isShowing: isShowing, holdsTimers: holdsTimers)
    if timer.isOver {
      if isOpen { leave(at: now) }
    } else {
      update(isPlaying: isPlaying)
      if isShowing { actionsAreFixed = true }
    }
  }

  func withdraw(at now: Date) {
    if isShowing { leave(at: now) } else { close() }
  }

  func close() {
    isOpen = false
    isShowing = false
    title.isVisible = false
  }

  private func leave(at now: Date) {
    close()
    leftAt = now
    backHold = PressHold(since: now, seconds: ControlRules.lateSelectSeconds)
  }

  /// A Select just after the offer left by itself is meant for the offer's Keep Watching, so the pause it causes is undone.
  private func noteSelect(isPlaying: Bool, now: Date) {
    guard isPlaying, let leftAt, now.timeIntervalSince(leftAt) <= Self.lateSelectSeconds else { return }
    self.leftAt = nil
    selectedAt = now
  }

  private func resumeIfSelectedLate(_ player: any PlayerControlling, now: Date) {
    guard let selectedAt else { return }
    self.selectedAt = nil
    if now.timeIntervalSince(selectedAt) <= Self.lateSelectSeconds { player.play() }
  }
}

@MainActor
extension PlayerChrome {
  /// The only way to an offer's buttons, so that each one holds Back off after it closes by itself.
  mutating func show(_ offer: LiveOfferPresenter) {
    contextualActions = offer.contextualActions
    backHold = offer.backHold
  }
}
