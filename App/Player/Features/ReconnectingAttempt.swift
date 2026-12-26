import AdAstraCore
import Foundation

struct ResumeSpot {
  var position: Double
  var date: Date?
  var wasBehind: Bool
  var wantsToPlay: Bool

  @MainActor
  init(sampling player: any PlayerControlling, isLive: Bool) {
    position = player.position
    date = player.currentDate
    let behind = LiveEdge.secondsBehind(position: player.position, seekable: player.seekableRange)
    wasBehind = isLive && LiveEdge.label(secondsBehind: behind) != nil
    wantsToPlay = player.wantsToPlay
  }

  @MainActor
  func restore(on player: any PlayerControlling, isLive: Bool) async {
    if isLive {
      guard wasBehind, let date else { return }
      _ = await DateSeeker(player: player).jump(to: date)
    } else if position > 0 {
      _ = await player.seek(to: position, tolerance: 0)
    }
  }
}

@MainActor
func waitUntilReady(_ events: AsyncStream<PlaybackEvent>, onFailure: (_ closedByRedirect: Bool) -> Void) async -> Bool {
  for await event in events {
    switch event {
    case .ready:
      return true
    case let .failed(message):
      onFailure(message == StreamPlayer.redirectFailure)
      return false
    default:
      continue
    }
  }
  return false
}

extension Reconnecting {
  var isBehind: Bool {
    let player = context.player
    return LiveEdge.label(
      secondsBehind: LiveEdge.secondsBehind(position: player.position, seekable: player.seekableRange)
    ) != nil
  }

  func startAttempt() {
    if attempt != nil, attemptAge < Self.attemptLimit { return }
    cancelAttempt()
    attemptID += 1
    let id = attemptID
    attemptAge = 0
    attempt = Task { [weak self] in await self?.run(id) }
  }

  func cancelAttempt() {
    attempt?.cancel()
    attempt = nil
    candidate?.close()
    candidate = nil
  }

  private func isCurrent(_ id: Int) -> Bool {
    id == attemptID && !isFinished && !Task.isCancelled
  }

  private func run(_ id: Int) async {
    defer { if id == attemptID { attempt = nil } }
    if isFirstTry, context.video.isLive {
      isFirstTry = false
      await refreshCatalog()
    }
    guard isCurrent(id) else { return }
    let video = newestVideo()
    if context.video.isLive, video.state == .ended { return leaveEnded() }
    guard let url = address.url(for: video) else {
      if address.isClosed(for: video) { leave(.couldNotReconnect(context.video)) }
      return
    }
    let player = context.makePlayer()
    candidate = player
    let events = player.events()
    player.isMuted = true
    player.load(url, isLive: context.video.isLive)
    let ready = await waitUntilReady(events) { closedByRedirect in
      address.failed(on: video, beforeStart: false, closedByRedirect: closedByRedirect)
    }
    guard ready, isCurrent(id) else { return discard(player) }
    await spot.restore(on: player, isLive: context.video.isLive)
    guard isCurrent(id) else { return discard(player) }
    swapIn(player, opened: video)
  }

  private func newestVideo() -> Video {
    context.services.catalog.state.catalog?.videos.first { $0.id == context.video.id } ?? context.video
  }

  private func swapIn(_ player: any PlayerControlling, opened video: Video) {
    opened = video
    player.isMuted = context.player.isMuted
    player.volume = context.player.volume
    candidate = nil
    context.swapPlayer(to: player)
    display.swaps += 1
    if spot.wantsToPlay { player.play() } else { recovered() }
  }

  private func discard(_ player: any PlayerControlling) {
    player.close()
    if candidate === player { candidate = nil }
  }
}
