struct LiveOfferTimer: Equatable {
  let lifetime: Double
  private(set) var shownSeconds: Double = 0

  var isOver: Bool { shownSeconds >= lifetime }

  mutating func tick(isShowing: Bool, holdsTimers: Bool) {
    guard isShowing, !holdsTimers else { return }
    shownSeconds += 1
  }
}
