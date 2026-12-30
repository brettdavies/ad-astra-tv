import AdAstraCore
import AVFoundation

/// Items match by one shared name, as the recordings have different addresses.
private final class OneItem: NSObject, AVPlayerPlaybackCoordinatorDelegate {
  static let shared = OneItem()

  func playbackCoordinator(_: AVPlayerPlaybackCoordinator, identifierFor _: AVPlayerItem) -> String { "together" }
}

extension StreamPlayer {
  func join(_ group: any SharedPlayback) {
    guard !isClosed, let medium = (group as? PlayGroup)?.medium else { return }
    let coordinator = avPlayer.playbackCoordinator
    coordinator.delegate = OneItem.shared
    // Without `.stallRecovery` the others play on while one has no data.
    coordinator.suspensionReasonsThatTriggerWaiting = [.playingInterstitial]
    do {
      try coordinator.coordinate(using: medium)
      isInGroup = true
      // The pause a player makes at its end would reach every member.
      avPlayer.actionAtItemEnd = .none
    } catch {
      DebugLog.write("join failed: \(error.localizedDescription)")
    }
  }

  var isSuspended: Bool { !avPlayer.playbackCoordinator.suspensionReasons.isEmpty }

  func leaveGroup() {
    // With no new time: a player that closes or is replaced must not move the others.
    suspension?.end()
    suspension = nil
    guard isInGroup else { return }
    isInGroup = false
    try? avPlayer.playbackCoordinator.coordinate(using: nil)
    avPlayer.actionAtItemEnd = .pause
  }

  func stepOut() {
    guard isInGroup, suspension == nil else { return }
    let reason = AVCoordinatedPlaybackSuspension.Reason(rawValue: "full-screen")
    suspension = avPlayer.playbackCoordinator.beginSuspension(for: reason)
    // Its end is its own now: a pause there reaches nobody.
    avPlayer.actionAtItemEnd = .pause
  }

  func stepBack() {
    suspension?.end(proposingNewTime: avPlayer.currentTime())
    suspension = nil
    if isInGroup { avPlayer.actionAtItemEnd = .none }
  }

  /// Waiting for the others is no stop of this video's own, so it starts no reconnect.
  static func waitingState(for reason: AVPlayer.WaitingReason?) -> PlayState {
    reason == .waitingForCoordinatedPlayback ? .paused : .waiting
  }
}
