import AdAstraCore
import AVFoundation
import CoreMedia

extension StreamPlayer {
  static let timescale: CMTimeScale = 90000

  var isMuted: Bool {
    get { avPlayer.isMuted }
    set { avPlayer.isMuted = newValue }
  }

  var volume: Float {
    get { avPlayer.volume }
    set { avPlayer.volume = newValue }
  }

  var waitsToMinimizeStalling: Bool {
    get { avPlayer.automaticallyWaitsToMinimizeStalling }
    set { avPlayer.automaticallyWaitsToMinimizeStalling = newValue }
  }

  var position: Double {
    let seconds = avPlayer.currentTime().seconds
    return seconds.isFinite ? seconds : 0
  }

  /// The recording's own date, also when the item plays with steady ones.
  var currentDate: Date? {
    if let loader { return loader.date(at: position) }
    return avPlayer.currentItem?.currentDate()
  }

  var fixedPoint: FixedPoint? { loader?.fixedPoint }

  var clockZero: Double? { loader?.clockZero }

  var isReady: Bool {
    avPlayer.currentItem?.status == .readyToPlay && (loader == nil || loader?.clockZero != nil)
  }

  func date(at place: Double) -> Date? { loader?.date(at: place) }

  var seekableRange: ClosedRange<Double>? {
    let ranges = (avPlayer.currentItem?.seekableTimeRanges ?? []).map(\.timeRangeValue).filter(\.isValid)
    guard let first = ranges.first, let last = ranges.last else { return nil }
    let start = first.start.seconds
    let end = last.end.seconds
    guard start.isFinite, end.isFinite, start <= end else { return nil }
    return start ... end
  }

  var duration: Double? {
    guard let time = avPlayer.currentItem?.duration, time.isNumeric else { return nil }
    let seconds = time.seconds
    return seconds.isFinite && seconds > 0 ? seconds : nil
  }

  var hostTime: Double {
    CMClockGetTime(CMClockGetHostTimeClock()).seconds
  }

  func seek(to seconds: Double, tolerance: Double) async -> Bool {
    let target = CMTime(seconds: seconds, preferredTimescale: Self.timescale)
    let slack = tolerance > 0 ? CMTime(seconds: tolerance, preferredTimescale: Self.timescale) : .zero
    return await avPlayer.seek(to: target, toleranceBefore: slack, toleranceAfter: slack)
  }

  func seek(to date: Date) async -> Bool {
    // AVPlayer.seek(to: Date) never calls back on a growing event playlist; a seek by position does.
    // A steady item's own dates are not the recording's, so a date seek on it would land elsewhere.
    if loader != nil, currentDate == nil { return false }
    guard let now = currentDate else { return await avPlayer.seek(to: date) }
    return await seek(to: position + date.timeIntervalSince(now), tolerance: 1)
  }

  func preroll() async -> Bool {
    guard avPlayer.currentItem?.status == .readyToPlay, avPlayer.rate == 0 else { return false }
    return await avPlayer.preroll(atRate: 1)
  }

  func closeAsRedirected() {
    fail(Self.redirectFailure)
    close()
  }

  func observe(_ item: AVPlayerItem) {
    itemObservation = item.observe(\.status) { [weak self] _, _ in
      Task { @MainActor in self?.itemStatusChanged() }
    }
    listen(.AVPlayerItemPlaybackStalled, item: item) { player, _ in player.reportStall() }
    listen(.AVPlayerItemDidPlayToEndTime, item: item) { player, _ in player.reportEnded() }
    listen(.AVPlayerItemFailedToPlayToEndTime, item: item) { player, cause in
      player.fail(cause ?? player.avPlayer.currentItem?.error?.localizedDescription)
    }
    listen(.AVPlayerItemNewAccessLogEntry, item: item) { player, _ in player.checkRedirect() }
  }

  func listen(
    _ name: Notification.Name, item: AVPlayerItem, handler: @escaping @MainActor (StreamPlayer, String?) -> Void
  ) {
    let token = NotificationCenter.default.addObserver(forName: name, object: item, queue: .main) { [weak self] note in
      let cause = (note.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? NSError)?.localizedDescription
      MainActor.assumeIsolated {
        if let self { handler(self, cause) }
      }
    }
    itemTokens.append(token)
  }

  func removeItemObservers() {
    itemObservation = nil
    for token in itemTokens { NotificationCenter.default.removeObserver(token) }
    itemTokens = []
  }

  func itemStatusChanged() {
    guard let item = avPlayer.currentItem, !isClosed else { return }
    if item.status != .unknown, loader?.isRefused == true { return closeAsRedirected() }
    switch item.status {
    case .readyToPlay:
      if let loader, loader.clockZero == nil {
        fail("The video has no steady dates.")
      } else if checkRedirect() {
        send(.ready)
      }
      let size = item.presentationSize
      DebugLog.write("ready after \(loadedAt.duration(to: .now)), \(Int(size.width))x\(Int(size.height))")
    case .failed:
      fail(item.error?.localizedDescription)
    default:
      break
    }
  }
}
