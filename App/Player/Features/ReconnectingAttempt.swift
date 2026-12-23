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
}

extension Reconnecting {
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
    if context.video.isLive, video.state == .ended { return leave(nil) }
    guard let url = address.url(for: video) else {
      if address.isClosed(for: video) { leave(.couldNotReconnect(context.video)) }
      return
    }
    let player = context.makePlayer()
    candidate = player
    let events = player.events()
    player.isMuted = true
    player.load(url, isLive: context.video.isLive)
    guard await isReady(events, on: video), isCurrent(id) else { return discard(player) }
    await jump(player)
    guard isCurrent(id) else { return discard(player) }
    swapIn(player, opened: video)
  }

  private func newestVideo() -> Video {
    let catalog: Catalog? =
      switch context.services.catalog.state {
      case let .ready(catalog, _): catalog
      case let .noConnection(catalog): catalog
      default: nil
      }
    return catalog?.videos.first { $0.id == context.video.id } ?? context.video
  }

  private func isReady(_ events: AsyncStream<PlaybackEvent>, on video: Video) async -> Bool {
    for await event in events {
      switch event {
      case .ready:
        return true
      case let .failed(message):
        address.failed(on: video, beforeStart: false, closedByRedirect: message == StreamPlayer.redirectFailure)
        return false
      default:
        continue
      }
    }
    return false
  }

  private func jump(_ player: any PlayerControlling) async {
    if context.video.isLive {
      guard spot.wasBehind, let date = spot.date else { return }
      _ = await DateSeeker(player: player).jump(to: date)
    } else if spot.position > 0 {
      _ = await player.seek(to: spot.position, tolerance: 0)
    }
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
