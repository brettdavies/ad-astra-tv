import UIKit

@MainActor
final class LiveOfferPresenter {
  let title = OfferTitleState()

  private let lifetime: Double
  private let actions: [UIAction]
  private var timer: LiveOfferTimer
  private var announcement = ""
  private var hasAnnounced = false
  private(set) var isOpen = false
  private(set) var isShowing = false

  var contextualActions: [UIAction] { isShowing ? actions : [] }

  init(lifetime: Double, actions: [UIAction]) {
    self.lifetime = lifetime
    self.actions = actions
    timer = LiveOfferTimer(lifetime: lifetime)
  }

  func open(title words: String, showsLiveBadge: Bool, announcement: String) {
    title.title = words
    title.showsLiveBadge = showsLiveBadge
    self.announcement = announcement
    hasAnnounced = false
    timer = LiveOfferTimer(lifetime: lifetime)
    isOpen = true
  }

  func update(isPlaying: Bool, barVisible: Bool) {
    let shows = isOpen && isPlaying && !barVisible
    guard shows != isShowing else { return }
    isShowing = shows
    title.isVisible = shows
    if shows, !hasAnnounced {
      hasAnnounced = true
      Announcer.post(announcement)
    }
  }

  func tick(isPlaying: Bool, barVisible: Bool, holdsTimers: Bool) {
    timer.tick(isShowing: isShowing, holdsTimers: holdsTimers)
    if timer.isOver {
      close()
    } else {
      update(isPlaying: isPlaying, barVisible: barVisible)
    }
  }

  func dismissIfShowing() {
    if isShowing { close() }
  }

  func close() {
    isOpen = false
    isShowing = false
    title.isVisible = false
  }
}
