import AdAstraCore
import AVFoundation
import CoreMedia

@MainActor
final class StreamPlayer: PlayerControlling {
  static let redirectFailure = "The video moved to a host that is not allowed."
  private(set) static var openCount = 0

  let avPlayer = AVPlayer()
  private(set) var isClosed = false
  private(set) var stallCount = 0

  var metadata: PlayerMetadata? {
    didSet { avPlayer.currentItem?.externalMetadata = metadata?.externalMetadata ?? [] }
  }

  var maximumHeight: Int? {
    didSet { avPlayer.currentItem.map(applyLimits) }
  }

  var forwardBuffer: Double = 0 {
    didSet { avPlayer.currentItem.map(applyLimits) }
  }

  var hasHighNetworkPriority = false {
    didSet { avPlayer.networkResourcePriority = hasHighNetworkPriority ? .high : .default }
  }

  private let hosts: StreamHosts?
  /// Held here because an asset holds its loader weakly.
  private(set) var loader: SteadyLoader? {
    didSet { oldValue?.cancel() }
  }

  private var listeners: [UUID: AsyncStream<PlaybackEvent>.Continuation] = [:]
  private var playerObservation: NSKeyValueObservation?
  private var rateToken: (any NSObjectProtocol)?
  var itemObservation: NSKeyValueObservation?
  var itemTokens: [any NSObjectProtocol] = []
  var isInGroup = false
  var suspension: AVCoordinatedPlaybackSuspension?
  private(set) var wantsToPlay = false
  private var isStalled = false
  private var isPausedBySystem = false
  private var hasShownFirstFrame = false
  var loadedAt = ContinuousClock.now
  private(set) var state: PlayState = .paused

  init(hosts: StreamHosts?) {
    self.hosts = hosts
    avPlayer.audiovisualBackgroundPlaybackPolicy = .pauses
    Self.openCount += 1
    playerObservation = avPlayer.observe(\.timeControlStatus) { [weak self] _, _ in
      Task { @MainActor in self?.timeControlChanged() }
    }
    let reasonKey = AVPlayer.rateDidChangeReasonKey
    rateToken = NotificationCenter.default.addObserver(
      forName: AVPlayer.rateDidChangeNotification, object: avPlayer, queue: .main
    ) { [weak self] note in
      let reason = note.userInfo?[reasonKey] as? String
      MainActor.assumeIsolated { self?.rateChanged(reason: reason) }
    }
    DebugLog.write("player opened, open=\(Self.openCount)")
  }

  func events() -> AsyncStream<PlaybackEvent> {
    let (stream, continuation) = AsyncStream.makeStream(of: PlaybackEvent.self)
    guard !isClosed else {
      continuation.finish()
      return stream
    }
    let id = UUID()
    listeners[id] = continuation
    continuation.onTermination = { [weak self] _ in
      Task { @MainActor in self?.listeners[id] = nil }
    }
    return stream
  }

  func load(_ url: URL, isLive: Bool, fixedPoint: FixedPoint?) {
    guard !isClosed else { return }
    guard mayLoad(url) else {
      pause()
      removeItemObservers()
      avPlayer.replaceCurrentItem(with: nil)
      loader = nil
      fail("The address is not on the list of video hosts.")
      return
    }
    removeItemObservers()
    hasShownFirstFrame = false
    isStalled = false
    wantsToPlay = false
    loadedAt = .now

    loader = fixedPoint.map(makeLoader)
    let item = loader.map { AVPlayerItem(asset: $0.asset(for: url)) } ?? AVPlayerItem(url: url)
    item.canUseNetworkResourcesForLiveStreamingWhilePaused = isLive
    item.externalMetadata = metadata?.externalMetadata ?? []
    applyLimits(to: item)
    observe(item)
    avPlayer.replaceCurrentItem(with: item)
    DebugLog.write("load \(isLive ? "live" : "recorded") \(url.host ?? "")")
  }

  func play() {
    guard !isClosed else { return }
    wantsToPlay = true
    avPlayer.play()
  }

  func pause() {
    wantsToPlay = false
    avPlayer.pause()
    if state == .waiting { setState(.paused) }
  }

  func start(at seconds: Double, hostTime: Double) {
    guard !isClosed, !avPlayer.automaticallyWaitsToMinimizeStalling else { return }
    wantsToPlay = true
    avPlayer.setRate(
      1,
      time: CMTime(seconds: seconds, preferredTimescale: Self.timescale),
      atHostTime: CMTime(seconds: hostTime, preferredTimescale: 1_000_000_000)
    )
  }

  func close() {
    guard !isClosed else { return }
    isClosed = true
    wantsToPlay = false
    leaveGroup()
    avPlayer.pause()
    playerObservation = nil
    if let rateToken { NotificationCenter.default.removeObserver(rateToken) }
    rateToken = nil
    removeItemObservers()
    avPlayer.replaceCurrentItem(with: nil)
    loader = nil
    setState(.paused)
    for continuation in listeners.values { continuation.finish() }
    listeners = [:]
    Self.openCount -= 1
    DebugLog.write("player closed, open=\(Self.openCount)")
  }

  private func applyLimits(to item: AVPlayerItem) {
    if let maximumHeight {
      let height = Double(maximumHeight)
      item.preferredMaximumResolution = CGSize(width: height * 16 / 9, height: height)
    } else {
      item.preferredMaximumResolution = .zero
    }
    item.preferredForwardBufferDuration = forwardBuffer
  }

  func send(_ event: PlaybackEvent) {
    for continuation in listeners.values { continuation.yield(event) }
  }

  private func timeControlChanged() {
    guard !isClosed else { return }
    switch avPlayer.timeControlStatus {
    case .playing:
      isPausedBySystem = false
      if isStalled {
        isStalled = false
        send(.resumed)
      }
      if !hasShownFirstFrame {
        hasShownFirstFrame = true
        send(.firstFrame)
        DebugLog.write("first frame after \(loadedAt.duration(to: .now))")
      }
      setState(.playing)
    case .waitingToPlayAtSpecifiedRate:
      setState(Self.waitingState(for: avPlayer.reasonForWaitingToPlay))
    case .paused:
      if isStallCandidate {
        Task { @MainActor [weak self] in
          try? await Task.sleep(for: .milliseconds(200))
          self?.confirmPause()
        }
      } else {
        setState(.paused)
      }
    @unknown default:
      break
    }
  }

  var isStallCandidate: Bool {
    wantsToPlay && !isPausedBySystem && !avPlayer.automaticallyWaitsToMinimizeStalling && !isAtEnd
  }

  private func confirmPause() {
    guard !isClosed, avPlayer.timeControlStatus == .paused else { return }
    if isStallCandidate { reportStall() } else { setState(.paused) }
  }

  func rateChanged(reason: String?) {
    guard !isClosed else { return }
    switch reason {
    case AVPlayer.RateDidChangeReason.setRateCalled.rawValue:
      wantsToPlay = avPlayer.rate > 0
      isPausedBySystem = false
    case AVPlayer.RateDidChangeReason.audioSessionInterrupted.rawValue,
         AVPlayer.RateDidChangeReason.appBackgrounded.rawValue:
      isPausedBySystem = true
    default:
      break
    }
  }

  private var isAtEnd: Bool {
    guard let duration else { return false }
    return position >= duration - 0.5
  }

  func reportStall() {
    guard !isStalled else { return }
    isStalled = true
    stallCount += 1
    DebugLog.write("stalled, count=\(stallCount)")
    send(.stalled)
    setState(.waiting)
  }

  func reportEnded() {
    wantsToPlay = false
    isStalled = false
    send(.ended)
  }

  func fail(_ cause: String?) {
    let message = cause ?? "The video could not be played."
    DebugLog.write("failed: \(message)")
    send(.failed(message))
  }

  private func setState(_ new: PlayState) {
    guard state != new else { return }
    state = new
    send(.state(new))
  }

  @discardableResult
  func checkRedirect() -> Bool {
    guard !isClosed, hosts != nil, let events = avPlayer.currentItem?.accessLog()?.events else { return true }
    return check(addresses: events.compactMap(\.uri))
  }

  @discardableResult
  func check(addresses: [String]) -> Bool {
    for address in addresses {
      let url = URL(string: address).map(SteadyLoader.real)
      if url.map(mayServe) != true {
        DebugLog.write("redirected to \(url?.host ?? "?"), closing")
        closeAsRedirected()
        return false
      }
    }
    return true
  }

  private func makeLoader(_ fixedPoint: FixedPoint) -> SteadyLoader {
    SteadyLoader(fixedPoint: fixedPoint) { [hosts] asked, answered in
      guard let hosts else { return true }
      return answered == asked ? Self.mayLoad(asked, hosts: hosts) : Self.mayServe(answered, hosts: hosts)
    }
  }

  private func mayLoad(_ url: URL) -> Bool {
    guard let hosts else { return true }
    return Self.mayLoad(url, hosts: hosts)
  }

  private func mayServe(_ url: URL) -> Bool {
    guard let hosts else { return true }
    return Self.mayServe(url, hosts: hosts)
  }

  /// The catalog's host is accepted for the address that is loaded. The redirect check runs after the system has
  /// fetched an address and closes the player once a logged address is on a host outside the video hosts.
  nonisolated static func mayLoad(_ url: URL, hosts: StreamHosts) -> Bool {
    hosts.allowsStream(url) || hosts.allowsCatalogFile(url)
  }

  nonisolated static func mayServe(_ url: URL, hosts: StreamHosts) -> Bool {
    hosts.allowsStream(url)
  }
}
