import AdAstraCore
import Foundation
import Observation

/// Keeps past launches in step: one start for all, one clock, and a correction only when something moved them.
@MainActor @Observable
final class LaunchTogether {
  static let holdSeconds: Double = 10
  static let joinLeadSeconds: Double = 2

  struct Run {
    let serial: Int
    var pending: Set<String>
    var placed: [String: Double] = [:]
    var failed: Set<String> = []
  }

  private(set) var isOn = false
  let readout = SharedClock()

  @ObservationIgnored unowned let multiview: MultiviewModel
  @ObservationIgnored var keeper = StepKeeper()
  @ObservationIgnored var viewerWantsPlay = true
  @ObservationIgnored var pendingCheck = false
  @ObservationIgnored var serial = 0
  @ObservationIgnored var run: Run?
  @ObservationIgnored var holding: String?
  @ObservationIgnored var joining: Set<String> = []
  @ObservationIgnored var jobs: [Task<Void, Never>] = []
  @ObservationIgnored var rowFiles: Set<String> = []

  init(multiview: MultiviewModel) {
    self.multiview = multiview
  }

  var services: AppServices { multiview.services }
  var tiles: [TileModel] { multiview.tiles }
  var active: [TileModel] { tiles.filter { !$0.playback.isOver && !$0.isLent && liftoff(of: $0) != nil } }
  var steady: [TileModel] {
    active.filter { !joining.contains($0.id) && !$0.isHeldByTogether && $0.phase != .reconnecting }
  }

  var controls: TogetherControls {
    if isOn { return .on(hasNextMoment: nextMomentSeconds != nil) }
    return TogetherRules.isOffered(for: tiles.map(\.video), file: file(of:)) ? .offered : .unavailable
  }

  private var nextMomentSeconds: Double? {
    guard let now = leader(among: active).flatMap(clock(of:)) else { return nil }
    return TogetherRules.nextMoment(after: now, in: active.map(moments(of:)))
  }

  func file(of video: Video) -> LaunchFile? {
    video.launchID.flatMap { services.launches.launchFile($0) }
  }

  func liftoff(of tile: TileModel) -> Date? {
    TogetherRules.liftoff(of: tile.video, file: file(of: tile.video))
  }

  func clock(of tile: TileModel) -> Double? {
    guard let liftoff = liftoff(of: tile), let date = tile.player.currentDate else { return nil }
    return TogetherRules.clock(of: date, liftoff: liftoff)
  }

  func moments(of tile: TileModel) -> [Moment] {
    Moments.list(from: file(of: tile.video), liveEdge: nil)
  }

  func leader(among group: [TileModel]) -> TileModel? {
    group.first { $0.id == multiview.soundID } ?? group.first
  }

  func readings(of group: [TileModel]) -> [StepReading] {
    group.map { StepReading(id: $0.id, position: $0.player.position, clock: clock(of: $0)) }
  }

  func tile(_ id: String) -> TileModel? { multiview.tile(id) }

  func turnOn() {
    guard !isOn, controls == .offered else { return }
    isOn = true
    for tile in tiles { tile.setTogether(true) }
    begin(clock: nil)
  }

  func turnOff() {
    guard isOn else { return }
    cancelWork()
    isOn = false
    for tile in tiles { tile.setTogether(false) }
    if viewerWantsPlay {
      for tile in tiles where !tile.playback.isOver && !tile.isLent && !tile.player.wantsToPlay { tile.player.play() }
    }
    keeper = StepKeeper()
    viewerWantsPlay = true
    pendingCheck = false
    readout.hide()
    releaseRowFiles()
  }

  func close() {
    cancelWork()
    releaseRowFiles()
  }

  func liftoff() {
    guard isOn else { return }
    begin(clock: nil)
  }

  func nextMoment() {
    guard isOn, let now = leader(among: active).flatMap(clock(of:)),
          let moment = TogetherRules.nextMoment(after: now, in: active.map(moments(of:)))
    else { return }
    begin(clock: TogetherRules.target(forMoment: moment))
  }

  func togglePlayPause() {
    guard run == nil, holding == nil else { return }
    if viewerWantsPlay {
      viewerWantsPlay = false
      for tile in active { tile.player.pause() }
    } else {
      resumeAfterPause(active)
    }
  }

  func resumeAfterInterruption() {
    guard isOn, viewerWantsPlay, run == nil, holding == nil else { return }
    resumeAfterPause(active)
  }

  func returned(_ tile: TileModel) {
    guard isOn, !multiview.isInBackground else { return }
    viewerWantsPlay = tile.player.wantsToPlay
    if viewerWantsPlay { pendingCheck = true } else { for other in active { other.player.pause() } }
  }

  func tick() {
    guard isOn else { return }
    refreshReadout()
    guard pendingCheck, viewerWantsPlay, run == nil, holding == nil, joining.isEmpty, !multiview.isFullScreen,
          !multiview.isInBackground
    else { return }
    check()
  }

  func refreshReadout() {
    let lead = leader(among: active)
    let seconds = lead.flatMap(clock(of:))
    var names: [String: String] = [:]
    var clocks: [String: Double] = [:]
    for tile in active {
      if let seconds, let name = TogetherRules.name(at: seconds, in: moments(of: tile)) { names[tile.id] = name }
      if let own = clock(of: tile) { clocks[tile.id] = own }
    }
    readout.update(seconds: seconds, names: names, clocks: clocks)
  }

  private func check() {
    let group = steady
    guard let lead = leader(among: group) else { return }
    let host = lead.player.hostTime
    switch keeper.check(readings(of: group), leader: lead.id, isPlaying: true, hostTime: host) {
    case .settling:
      break
    case .inStep:
      pendingCheck = false
    case let .correct(plan):
      pendingCheck = false
      send(plan)
    case let .startAgain(clock):
      pendingCheck = false
      begin(clock: clock)
    }
  }

  func send(_ plan: StepPlan) {
    for start in plan.starts { tile(start.id)?.player.start(at: start.at, hostTime: plan.hostTime) }
  }

  func resumeAfterPause(_ members: [TileModel]) {
    guard let lead = leader(among: members) else { return }
    let group = readings(of: members)
    let miss = StepKeeper.largestMiss(group, leader: lead.id)
    if miss > StepKeeper.startAgainSeconds, let clock = clock(of: lead) { return begin(clock: clock) }
    let host = lead.player.hostTime
    let aligns = miss > StepKeeper.toleranceSeconds
    send(StepKeeper.plan(group, leader: lead.id, isPlaying: false, hostTime: host, aligns: aligns))
    keeper.started(at: host)
    viewerWantsPlay = true
    pendingCheck = true
  }
}
