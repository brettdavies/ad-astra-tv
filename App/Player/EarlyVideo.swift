import AdAstraCore
import Foundation

/// Holds the one video that loads while its page is open, paused and out of sight, so that Play starts at once.
@MainActor
final class EarlyVideo {
  /// Longer than passing through a page takes, and short beside the time a viewer needs to read it.
  static let delay = 0.4
  /// Seconds of video to fetch while nobody watches. 0 would leave it to the system, which fetches far more.
  static let buffer = 1.0

  private let services: AppServices
  private var work: Task<Void, Never>?
  private var waiting: Waiting?

  init(services: AppServices) {
    self.services = services
  }

  /// Lets go of what it holds, and loads `video` at the place Play would start it.
  func show(_ video: Video?) {
    release()
    guard let video, !video.isLive, let url = video.playbackURLs.first else { return }
    let time = services.time
    work = Task { [weak self] in
      do { try await time.sleep(for: Self.delay) } catch { return }
      guard !Task.isCancelled, let self else { return }
      let place = services.savedPlaces.place(for: video.id) ?? 0
      let player = services.makePlayer()
      waiting = Waiting(player: player, url: url, place: place)
      player.forwardBuffer = Self.buffer
      let events = player.events()
      player.load(url, isLive: false)
      for await event in events {
        guard !Task.isCancelled else { return }
        switch event {
        case .ready where place > 0 && place < player.duration ?? .infinity:
          _ = await player.seek(to: place, tolerance: 0)
        case .failed:
          release()
        default: break
        }
      }
    }
  }

  /// Hands the player over, loaded or still loading. None when it holds another address, or waits at another place: that
  /// picture would show until the player has moved.
  func take(_ video: Video, at place: Double) -> (any PlayerControlling)? {
    guard let held = waiting, held.url == video.playbackURLs.first, held.place == place else { return nil }
    waiting = nil
    work?.cancel()
    work = nil
    held.player.forwardBuffer = 0
    return held.player
  }

  func release() {
    work?.cancel()
    work = nil
    waiting?.player.close()
    waiting = nil
  }

  private struct Waiting {
    let player: any PlayerControlling
    let url: URL
    let place: Double
  }
}
