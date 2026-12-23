import AdAstraCore

@MainActor
extension ReelPlayer.Ending {
  /// `nil` leaves the policy as the reel set it, so a recording that finishes keeps the viewer's saved place.
  var placePolicy: PlacePolicy? {
    switch self {
    case .finished: nil
    case .stopped, .scrubbed, .failed, .reachedLive: .save
    case .movedAway: .after(seconds: MomentsJump.keepSeconds)
    }
  }
}
