import AdAstraCore
import Foundation

extension PlayerModel {
  func begin() {
    guard let url = video.playbackURLs.first else {
      send(.playback(.failed("This video has no stream address.")))
      return
    }
    openSession()
    if options.soundRise > 0 { player.volume = 0 }
    player.load(url, isLive: video.isLive)
    player.play()
    feature(ResumePlace.self)?.jumpToPlace()
  }

  private func openSession() {
    guard let session else { return }
    do { try session.activate() } catch { DebugLog.write("audio session: \(error.localizedDescription)") }
    session.resumeAfterInterruption(
      wantsToPlay: { [weak self] in self?.player.wantsToPlay ?? false },
      resume: { [weak self] in self?.player.play() },
      pause: { [weak self] in
        guard let player = self?.player, player.state != .playing else { return }
        player.pause()
      }
    )
  }

  func watchPlayer() {
    let events = player.events()
    tasks.player?.cancel()
    tasks.player = Task { [weak self] in
      for await event in events { self?.playerEvent(event) }
    }
  }

  func fetchArtwork() {
    guard let address = PlayerArtwork.address(for: video) else { return }
    tasks.artwork = Task { [weak self, loadArtwork] in
      let data = await loadArtwork(address)
      guard let self, !Task.isCancelled, !isClosed, let data else { return }
      artwork = data
      refresh()
    }
  }

  func watchCatalog() {
    let events = services.catalog.events()
    tasks.catalog = Task { [weak self] in
      for await event in events { self?.send(.catalog(event)) }
    }
  }

  func runTicks() {
    tasks.tick = Task { [weak self] in
      while !Task.isCancelled {
        guard let time = self?.services.time else { return }
        do { try await time.sleep(for: 1) } catch { return }
        self?.tick()
      }
    }
  }

  private func tick() {
    if player.state == .playing {
      keeper.tick(elapsed: 1, position: player.position, duration: player.duration)
    }
    send(.tick)
  }

  private func playerEvent(_ event: PlaybackEvent) {
    if event == .firstFrame { raiseSound() }
    send(.playback(event))
  }

  private func raiseSound() {
    guard options.soundRise > 0, tasks.sound == nil else { return }
    let steps = max(1, Int(options.soundRise * 4))
    let interval = options.soundRise / Double(steps)
    tasks.sound = Task { [weak self] in
      for step in 1 ... steps {
        guard let time = self?.services.time else { return }
        do { try await time.sleep(for: interval) } catch { return }
        self?.player.volume = Float(step) / Float(steps)
      }
    }
  }

  func playPausePressed() {
    let pressed = player
    let wasPaused = pressed.state == .paused
    Task { [weak self] in
      try? await self?.services.time.sleep(for: Self.playPauseDelay)
      guard let self, !isClosed, cover == nil, player === pressed, (pressed.state == .paused) == wasPaused else { return }
      if wasPaused { pressed.play() } else { pressed.pause() }
    }
  }

  /// AVKit ignores Play/Pause until about 60 s are seekable; the wait lets it act first on a longer stream, so one press never toggles twice.
  static let playPauseDelay = 0.25

  struct Tasks {
    var player: Task<Void, Never>?
    var catalog: Task<Void, Never>?
    var tick: Task<Void, Never>?
    var sound: Task<Void, Never>?
    var artwork: Task<Void, Never>?

    func cancelAll() {
      player?.cancel()
      catalog?.cancel()
      tick?.cancel()
      sound?.cancel()
      artwork?.cancel()
    }
  }
}
