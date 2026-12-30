import AdAstraCore
import AVFoundation

/// The players that stay in step through Apple's coordination: what one of them is told, all of them do.
@MainActor
final class PlayGroup: SharedPlayback {
  static let stepSeconds: Double = 0.02
  static let arriveSeconds: Double = 8
  private static let pollSeconds: Double = 0.01

  let medium = AVPlaybackCoordinationMedium()
  private(set) var members: [any PlayerControlling] = []
  private var movesSent = 0
  private var movesAnswered = 0

  /// The members that send to the others: the system suspends one that is stalled or away.
  private var able: [any PlayerControlling] { members.filter { $0.isReady && !$0.isSuspended } }

  /// The member a press or a reading goes through.
  var lead: (any PlayerControlling)? { lead(besides: nil) }

  private func lead(besides skipped: (any PlayerControlling)?) -> (any PlayerControlling)? {
    able.first { $0 !== skipped } ?? members.first { $0.isReady && $0 !== skipped }
  }

  var clock: Double? { lead.flatMap(clock(of:)) }

  /// Nil until two members have data.
  var spread: Double? {
    let clocks = able.compactMap(clock(of:))
    guard clocks.count >= 2, let low = clocks.min(), let high = clocks.max() else { return nil }
    return high - low
  }

  func clock(of player: any PlayerControlling) -> Double? { player.clockZero.map { player.position - $0 } }

  func contains(_ player: any PlayerControlling) -> Bool { members.contains { $0 === player } }

  func add(_ player: any PlayerControlling) {
    guard !contains(player) else { return }
    members.append(player)
    player.join(self)
  }

  func remove(_ player: any PlayerControlling) {
    guard contains(player) else { return }
    members.removeAll { $0 === player }
    player.leaveGroup()
  }

  func removeAll(where goes: (any PlayerControlling) -> Bool = { _ in true }) {
    for player in members where goes(player) { remove(player) }
  }

  func stepOut(_ player: any PlayerControlling) {
    if contains(player) { player.stepOut() }
  }

  /// Brings the others to where `player` is; whether they play is for the caller to send.
  func stepBack(_ player: any PlayerControlling) {
    if contains(player) { player.stepBack() }
  }

  func isPast(_ player: any PlayerControlling, at clock: Double) -> Bool {
    player.clockZero.map { TogetherRules.isPast(place: $0 + clock, duration: player.duration) } ?? false
  }

  /// Who cannot make the jump, and so leaves before it: a video that would be past its end.
  func leaving(beforeJumpTo clock: Double) -> [any PlayerControlling] {
    members.filter { isPast($0, at: clock) }
  }

  /// A member that already plays or stands as asked may send nothing, so a caller can name one to pass over.
  func play(besides skipped: (any PlayerControlling)? = nil) {
    lead(besides: skipped)?.play()
  }

  func pause(besides skipped: (any PlayerControlling)? = nil) {
    lead(besides: skipped)?.pause()
  }

  /// One member is moved. Its answer may never come without data, so no wait for it is open-ended.
  func seek(to clock: Double) {
    guard let lead, let zero = lead.clockZero else { return }
    movesSent += 1
    let move = movesSent
    Task {
      _ = await lead.seek(to: max(0, zero + clock), tolerance: 0)
      movesAnswered = max(movesAnswered, move)
    }
  }

  /// Together, and no further past `clock` than a group that plays can have got.
  private func allStand(at clock: Double, since start: Date, time: any TimeSource) -> Bool {
    // A video that starts after `clock` stands, and runs on, from its own first second.
    let clocks = able.compactMap { player in
      player.clockZero.map { player.position - $0 - max(0, -$0 - clock) }
    }
    guard let low = clocks.min(), let high = clocks.max() else { return true }
    return high - low <= Self.stepSeconds && low >= clock - Self.stepSeconds
      && high <= clock + time.now.timeIntervalSince(start) + Self.stepSeconds
  }

  /// Returns once the move is answered and every member has got to `clock`, or after `arriveSeconds`.
  /// A player reports the place it was sent to before it is there, and a play sent then can undo the move.
  func arrive(at clock: Double, time: any TimeSource) async {
    let start = time.now
    let end = start.addingTimeInterval(Self.arriveSeconds)
    while time.now < end, movesAnswered < movesSent || !allStand(at: clock, since: start, time: time) {
      do { try await time.sleep(for: Self.pollSeconds) } catch { return }
    }
  }
}
