import AdAstraCore
import Foundation
import Observation

/// Keeps past launches in step: every video is dated from the same moment, and one group moves and plays them all.
@MainActor @Observable
final class LaunchTogether {
  static let holdSeconds: Double = 10
  static let jumpSeconds: Double = 1

  struct Run {
    /// Nil until the videos have loaded, when the mode's own start is wanted.
    var target: Double?
    var isMoving = false
    /// The videos the move waits for. One that loads for another reason holds nothing up.
    var waitsFor: Set<String> = []
  }

  private(set) var isOn = false
  var mode = TogetherMode.launch
  let readout = SharedClock()

  @ObservationIgnored unowned let multiview: MultiviewModel
  @ObservationIgnored var group = PlayGroup()
  @ObservationIgnored var viewerWantsPlay = true
  @ObservationIgnored var serial = 0
  @ObservationIgnored var run: Run?
  @ObservationIgnored var jobs: [Task<Void, Never>] = []
  @ObservationIgnored var joins: [String: [Task<Void, Never>]] = [:]
  /// The event last pressed, on the shared clock. A video that loads is dated from it.
  @ObservationIgnored var event: Double = 0
  @ObservationIgnored var checkIsDue = false
  @ObservationIgnored var hasPlayedForACheck = false
  @ObservationIgnored var hasStartedAgain = false
  /// Where the last start or jump sent the group, and when it played, until it has been looked at.
  @ObservationIgnored var sentTo: (clock: Double, at: Date)?
  /// Where the background found the videos: their pauses can leave one behind.
  @ObservationIgnored var leftAt: Double?
  @ObservationIgnored var knownClock: Double?
  /// Where on the shared clock the last press on Next Moment went.
  @ObservationIgnored var jumpedTo: Double?
  @ObservationIgnored var droppedRun: Run?
  @ObservationIgnored var droppedJoins: Set<String> = []
  @ObservationIgnored var rowFiles = LaunchFileRequests()

  init(multiview: MultiviewModel) {
    self.multiview = multiview
  }

  var services: AppServices { multiview.services }
  var usesTerms: Bool { services.preferences.spaceflightTerms }
  var tiles: [TileModel] { multiview.tiles }
  var joining: Set<String> { Set(joins.keys) }
  var active: [TileModel] {
    tiles.filter { !$0.playback.isOver && !$0.isLent && $0.phase != .reconnecting && zero(of: $0) != nil }
  }

  var controls: TogetherControls {
    if isOn { return .on(hasNextMoment: nextMomentSeconds != nil, mode: mode) }
    return canLaunch ? .offered : .unavailable
  }

  var canLaunch: Bool { TogetherRules.isOffered(for: tiles.map(\.video), mode: .launch, file: file(of:)) }

  /// The target while a start is prepared, as the videos are not there yet; otherwise where the group is.
  var sharedClock: Double? { run.map { $0.target ?? knownClock } ?? group.clock ?? knownClock }

  private var nextMomentSeconds: Double? {
    guard let now = sharedClock else { return nil }
    return TogetherRules.nextMoment(after: now, in: momentPictures, mode: mode)
  }

  var momentPictures: [(zero: Date, moments: [Moment])] {
    active.compactMap { tile in zero(of: tile).map { (zero: $0, moments: moments(of: tile)) } }
  }

  func file(of video: Video) -> LaunchFile? {
    video.launchID.flatMap { services.launches.launchFile($0) }
  }

  func zero(of tile: TileModel) -> Date? {
    TogetherRules.zero(of: tile.video, file: file(of: tile.video), mode: mode)
  }

  func fixedPoint(of tile: TileModel) -> FixedPoint? {
    zero(of: tile).map { FixedPoint(date: $0.addingTimeInterval(event), clock: event) }
  }

  /// By place once the video is dated from a fixed point; a video that plays with its own dates is read by them.
  func clock(of tile: TileModel) -> Double? {
    if let clock = group.clock(of: tile.player) { return clock }
    guard let zero = zero(of: tile), let date = tile.player.currentDate else { return nil }
    return TogetherRules.clock(of: date, liftoff: zero)
  }

  func moments(of tile: TileModel) -> [Moment] {
    Moments.list(from: file(of: tile.video), liveEdge: nil, words: services.launchWords(for: tile.video.launchID))
  }

  func tile(_ id: String) -> TileModel? { multiview.tile(id) }

  /// Turns on for the pictures that can line up; each one in `left` says it can't play.
  func turnOn(_ wanted: TogetherMode, leavingOut left: Set<String> = [], resuming: Bool = false) {
    let staying = tiles.filter { !left.contains($0.id) }
    guard !isOn, TogetherRules.isOffered(for: staying.map(\.video), mode: wanted, file: file(of:)) else { return }
    mode = wanted
    multiview.holdsStart = false
    for tile in tiles where left.contains(tile.id) { tile.apply(tile.playback.addressClosed()) }
    isOn = true
    for tile in tiles { tile.setTogether(true) }
    let first = resuming ? tiles.first : nil
    let plays = first?.player.wantsToPlay ?? viewerWantsPlay
    startOver(clock: first.flatMap(clock(of:)), plays: plays)
  }

  /// A mode turned on or switched: nothing pressed before it counts.
  func startOver(clock: Double?, plays: Bool = true) {
    event = 0
    jumpedTo = nil
    hasStartedAgain = false
    begin(clock: clock, plays: plays)
  }

  func turnOff() {
    guard isOn else { return }
    cancelWork()
    isOn = false
    mode = .launch
    group.removeAll()
    for tile in tiles {
      tile.setTogether(false)
      tile.spot.wantsToPlay = viewerWantsPlay
    }
    if viewerWantsPlay {
      for tile in tiles where !tile.playback.isOver && !tile.isLent && !tile.player.wantsToPlay { tile.player.play() }
    }
    viewerWantsPlay = true
    checkIsDue = false
    knownClock = nil
    jumpedTo = nil
    droppedRun = nil
    droppedJoins = []
    readout.hide()
    releaseRowFiles()
  }

  func close() {
    cancelWork()
    group.removeAll()
    releaseRowFiles()
  }

  /// Liftoff and Landing.
  func startAgain() {
    jumpedTo = nil
    jump(to: nil, event: 0)
  }

  func nextMoment() {
    guard isOn, let now = sharedClock,
          let start = TogetherRules.nextMoment(after: now, in: momentPictures, mode: mode),
          let moment = TogetherRules.event(startingAt: start, in: momentPictures, mode: mode)
    else { return }
    jumpedTo = start
    jump(to: start, event: moment)
    refreshReadout()
  }

  /// A press while the videos are being lined up is kept, and decides whether they play once they are.
  func togglePlayPause() {
    viewerWantsPlay.toggle()
    guard !multiview.holdsStart else { return }
    // A pause never waits. During a jump's wait some still show the old moment; at a start all wait to be placed.
    let isShown = run.map { !$0.isMoving && tiles.contains { !$0.awaitsPlace && group.contains($0.player) } } ?? true
    if !viewerWantsPlay {
      group.pause()
    } else if isShown {
      group.play()
      checkIsDue = true
    }
  }

  /// Leaves before it is paused, so that the pause is its own.
  func ended(_ tile: TileModel) {
    guard isOn else { return }
    group.remove(tile.player)
    tile.player.pause()
    if run == nil, !multiview.isInBackground { resendPress() }
  }

  func tick() {
    guard isOn else { return }
    keepWhoCanFollow()
    if run == nil { resendPress() }
    refreshReadout()
    check()
  }

  /// A video that was paused by itself or had no data when a press was made gets it on its own.
  private func resendPress() {
    for tile in tiles where !tile.isLent && group.contains(tile.player) && tile.player.isReady {
      guard tile.player.wantsToPlay != viewerWantsPlay else { continue }
      if viewerWantsPlay { tile.player.play() } else { tile.player.pause() }
    }
  }

  /// Videos that cannot follow leave; one whose old player got going again comes back.
  func keepWhoCanFollow() {
    group.removeAll { player in
      !tiles.contains { $0.player === player && $0.phase != .reconnecting && !$0.playback.isOver }
    }
    guard run == nil, !multiview.isInBackground else { return }
    for tile in active where !group.contains(tile.player) && !joining.contains(tile.id) { join(tile) }
  }

  /// A group that is out of step, or in step in the wrong place, stays so: every change is looked at once the videos
  /// have played, or stood paused, for a second.
  private func check() {
    // The viewer may move the videos there.
    if multiview.isFullScreen { sentTo = nil }
    let wanted: PlayState = viewerWantsPlay ? .playing : .paused
    let isReady = checkIsDue && run == nil && joins.isEmpty && !multiview.isFullScreen && !multiview.isInBackground
      && group.members.count >= 2 && group.members.allSatisfy { $0.state == wanted }
    guard isReady, hasPlayedForACheck else {
      hasPlayedForACheck = isReady
      return
    }
    checkIsDue = false
    hasPlayedForACheck = false
    guard let spread = group.spread, let clock = group.clock else { return }
    // Play only moves a group forward, and no faster than time, from where it was sent.
    let missed = sentTo.flatMap { sent in
      let played = services.time.now.timeIntervalSince(sent.at)
      return (-Self.jumpSeconds ... played + Self.jumpSeconds).contains(clock - sent.clock) ? nil : sent.clock
    }
    sentTo = nil
    guard missed != nil || spread > PlayGroup.stepSeconds else { return }
    // Paused, one move brings them together and nothing starts again.
    guard viewerWantsPlay else { return group.seek(to: missed ?? clock) }
    let words = missed.map { String(format: "sent to %.1f s, at %.1f s", $0, clock) }
      ?? String(format: "out of step by %.0f ms", spread * 1000)
    guard !hasStartedAgain else { return DebugLog.write("\(words) after a new start") }
    DebugLog.write("\(words), starting again")
    hasStartedAgain = true
    begin(clock: missed ?? clock)
  }
}
