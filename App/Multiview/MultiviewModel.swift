import AdAstraCore
import Observation

@MainActor @Observable
final class MultiviewModel {
  static let idleSeconds: Double = 8

  var session: MultiviewSession
  private(set) var tiles: [TileModel] = []
  var fullScreenID: String?
  private(set) var isIdle = false

  let services: AppServices

  @ObservationIgnored let playbackSession = PlaybackSession()
  @ObservationIgnored var isInBackground = false
  @ObservationIgnored var isClosed = false
  @ObservationIgnored var tasks: [Task<Void, Never>] = []
  @ObservationIgnored private var idle: Task<Void, Never>?
  @ObservationIgnored private let holdsTimers: @MainActor () -> Bool
  @ObservationIgnored private let onAllEnded: @MainActor () -> Void

  init(
    services: AppServices, session: MultiviewSession,
    holdsTimers: @escaping @MainActor () -> Bool = { AssistiveState.shared.holdsTimers },
    onAllEnded: @escaping @MainActor () -> Void
  ) {
    self.services = services
    self.session = session
    self.holdsTimers = holdsTimers
    self.onAllEnded = onAllEnded
  }

  var soundID: String? { session.soundID }
  var isFullScreen: Bool { fullScreenID != nil }
  var moreLine: String? { session.moreLiveCount > 0 ? TileWords.moreLive(session.moreLiveCount) : nil }
  var holdsTitles: Bool { !isIdle || holdsTimers() }

  func tile(_ id: String) -> TileModel? { tiles.first { $0.id == id } }

  func start() {
    guard tiles.isEmpty, !isClosed else { return }
    tiles = session.videos.map { video in
      TileModel(video: video, player: services.makePlayer(), services: services) { [weak self] tile, report in
        self?.received(report, from: tile)
      }
    }
    applyToAll()
    for tile in tiles { tile.start() }
    openAudioSession()
    announceOpening()
    watchCatalog()
    runTicks()
    noteActivity()
    DebugLog.write("multiview opened with \(tiles.count) tiles")
  }

  func close() {
    guard !isClosed else { return }
    isClosed = true
    for task in tasks { task.cancel() }
    tasks = []
    idle?.cancel()
    for tile in tiles { tile.close() }
    playbackSession.stop()
    DebugLog.write("multiview closed")
  }

  func moved(to id: String) {
    noteActivity()
    guard !isFullScreen, session.hear(id) else { return }
    applyToAll()
  }

  func togglePlayPause() {
    noteActivity()
    soundID.flatMap(tile)?.togglePlayPause()
  }

  func noteActivity() {
    isIdle = false
    idle?.cancel()
    guard !holdsTimers() else { return }
    idle = Task { [weak self] in
      guard let time = self?.services.time else { return }
      do { try await time.sleep(for: Self.idleSeconds) } catch { return }
      guard let self, !holdsTimers() else { return }
      isIdle = true
    }
  }

  func spoken(_ tile: TileModel) -> String {
    TileWords.spoken(
      TileDescription(
        title: tile.video.title, isLive: tile.video.isLive, behind: tile.behind, headsUp: tile.headsUp,
        phase: tile.phase, hasSound: tile.id == soundID, position: (session.index(of: tile.id) ?? 0) + 1,
        count: tiles.count
      )
    )
  }

  func applyToAll() {
    for tile in tiles where !tile.isLent {
      tile.configure(
        hasSound: tile.id == soundID, maximumHeight: session.maximumHeight, buffer: QualityRules.forwardBuffer
      )
    }
  }

  func received(_ report: TileReport, from tile: TileModel) {
    switch report {
    case .stalled:
      if session.recordStall(at: services.time.now) { applyToAll() }
      DebugLog.write("multiview stall on \(tile.id), height limit \(session.maximumHeight)")
    case .replaced:
      if !tile.isLent { applyToAll() }
    case let .outcome(outcome):
      outcomeReported(outcome, tile)
    }
  }

  private func outcomeReported(_ outcome: TileOutcome, _ tile: TileModel) {
    let title = tile.video.title
    switch outcome {
    case .none, .attempt(isFirst: false):
      break
    case .attempt(isFirst: true):
      Announcer.post(TileWords.dropped(title))
    case .recovered:
      if !tile.playback.isRelapsing { Announcer.post(TileWords.back(title)) }
    case .ended, .cannotPlay:
      let moved = session.finish(tile.id)
      applyToAll()
      let other = moved.flatMap(self.tile)?.video.title
      Announcer.post(outcome == .ended ? TileWords.ended(title, soundMovedTo: other) : TileWords.cannotPlay(title))
      if session.allFinished { onAllEnded() }
    }
  }

  private func announceOpening() {
    let live = session.videos.filter(\.isLive).count
    guard live >= 2, let sound = soundID.flatMap(tile) else { return }
    Announcer.post(TileWords.opened(liveCount: live, soundTitle: sound.video.title))
  }
}
