import AdAstraCore
import SwiftUI

extension MultiviewModel {
  func openAudioSession() {
    do { try playbackSession.activate() } catch { DebugLog.write("audio session: \(error.localizedDescription)") }
    playbackSession.resumeAfterInterruption(
      wantsToPlay: { [weak self] in self?.tiles.contains { $0.player.wantsToPlay } ?? false },
      resume: { [weak self] in
        for tile in self?.tiles ?? [] where !tile.playback.isOver && tile.player.wantsToPlay { tile.player.play() }
      },
      pause: { [weak self] in
        for tile in self?.tiles ?? [] where tile.player.state != .playing { tile.player.pause() }
      }
    )
  }

  func watchCatalog() {
    let events = services.catalog.events()
    tasks.append(
      Task { [weak self] in
        for await event in events { self?.catalogEvent(event) }
      }
    )
  }

  func runTicks() {
    tasks.append(
      Task { [weak self] in
        while !Task.isCancelled {
          guard let time = self?.services.time else { return }
          do { try await time.sleep(for: 1) } catch { return }
          self?.tick()
        }
      }
    )
  }

  func scenePhaseChanged(_ phase: ScenePhase) {
    guard phase == .background, !isInBackground, !isClosed else { return }
    isInBackground = true
    for tile in tiles { tile.pauseForBackground() }
  }

  func resume() {
    guard isInBackground, !isClosed else { return }
    isInBackground = false
    for tile in tiles { tile.resumeFromBackground() }
    noteActivity()
  }

  func hasLive(in catalog: Catalog, now: Date) -> Bool {
    tiles.contains { $0.video.isLive && !$0.playback.isOver && OpeningRules.isLive($0.id, in: catalog, now: now) }
  }

  private func catalogEvent(_ event: CatalogEvent) {
    guard case let .ended(videos) = event else { return }
    for tile in tiles where videos.contains(where: { $0.id == tile.id }) { tile.catalogEnded() }
  }

  private func tick() {
    guard !isInBackground, !isClosed else { return }
    let now = services.time.now
    for tile in tiles { tile.tick(now: now) }
  }
}
