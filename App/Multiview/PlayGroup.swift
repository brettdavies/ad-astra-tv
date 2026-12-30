import AdAstraCore
import AVFoundation

/// The players that stay in step through Apple's coordination: what one of them is told, all of them do.
@MainActor
final class PlayGroup: SharedPlayback {
  static let stepSeconds: Double = 0.02
  static let arriveSeconds: Double = 1
  private static let pollSeconds: Double = 0.01

  let medium = AVPlaybackCoordinationMedium()
  private(set) var members: [any PlayerControlling] = []
  private var outside: Set<ObjectIdentifier> = []

  private var inside: [any PlayerControlling] { members.filter { !outside.contains(ObjectIdentifier($0)) } }

  /// The member a press or a reading goes through. A stalled or stepped-out one sends nothing to the others.
  var lead: (any PlayerControlling)? { inside.first { $0.state != .waiting } ?? inside.first }

  var clock: Double? { lead.flatMap(clock(of:)) }

  /// Nil until two members have data.
  var spread: Double? {
    let clocks = inside.filter { $0.state != .waiting }.compactMap(clock(of:))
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
    outside.remove(ObjectIdentifier(player))
    player.leaveGroup()
  }

  func removeAll(where goes: (any PlayerControlling) -> Bool = { _ in true }) {
    for player in members where goes(player) { remove(player) }
  }

  func stepOut(_ player: any PlayerControlling) {
    guard contains(player), outside.insert(ObjectIdentifier(player)).inserted else { return }
    player.stepOut()
  }

  /// Brings the others to where `player` is; whether they play is for the caller to send.
  func stepBack(_ player: any PlayerControlling) {
    guard outside.remove(ObjectIdentifier(player)) != nil else { return }
    player.stepBack()
  }

  func isPast(_ player: any PlayerControlling, at clock: Double) -> Bool {
    player.clockZero.map { TogetherRules.isPast(place: $0 + clock, duration: player.duration) } ?? false
  }

  /// Who cannot make the jump, and so leaves before it: a video that would be past its end.
  func leaving(beforeJumpTo clock: Double) -> [any PlayerControlling] {
    members.filter { isPast($0, at: clock) }
  }

  func play() {
    if let lead { lead.play() }
  }

  func pause() {
    if let lead { lead.pause() }
  }

  /// One member is moved, and its answer is not waited for: it may never come without data.
  func seek(to clock: Double) {
    guard let lead, let zero = lead.clockZero else { return }
    Task { _ = await lead.seek(to: max(0, zero + clock), tolerance: 0) }
  }

  /// Returns once every member stands at `clock`, or after `arriveSeconds`.
  func arrive(at clock: Double, time: any TimeSource) async {
    let end = time.now.addingTimeInterval(Self.arriveSeconds)
    while time.now < end, !members.allSatisfy({ abs((self.clock(of: $0) ?? clock) - clock) <= Self.stepSeconds }) {
      do { try await time.sleep(for: Self.pollSeconds) } catch { return }
    }
  }
}
