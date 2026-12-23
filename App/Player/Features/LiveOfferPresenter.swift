import UIKit

@MainActor
final class LiveOfferPresenter {
  let title = OfferTitleState()

  private let lifetime: Double
  private let actions: [UIAction]
  private let announce: @MainActor (String) -> Void
  private var timer: LiveOfferTimer
  private var announcement = ""
  private var hasAnnounced = false
  private(set) var isOpen = false
  private(set) var isShowing = false

  var contextualActions: [UIAction] { isShowing ? actions : [] }

  init(lifetime: Double, actions: [UIAction], announce: @escaping @MainActor (String) -> Void = { Announcer.post($0) }) {
    self.lifetime = lifetime
    self.actions = actions
    self.announce = announce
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
    if shows, !hasAnnounced {
      hasAnnounced = true
      announce(announcement)
    }
    guard shows != isShowing else { return }
    isShowing = shows
    title.isVisible = shows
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
