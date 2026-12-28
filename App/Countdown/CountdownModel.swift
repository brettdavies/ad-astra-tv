import AdAstraCore
import Foundation
import Observation

@MainActor @Observable
final class CountdownModel {
  #if DEBUG
  static let restSeconds: Double = ProcessInfo.processInfo.environment["REST_AFTER"].flatMap(Double.init) ?? 20
  #else
  static let restSeconds: Double = 20
  #endif
  /// How long the screen stays lit once there is nothing left to count down to.
  static let endedSeconds: Double = 300
  static let moveSeconds: Double = 30
  static let spotCount = 4
  static let wakeReason = "countdown"
  static let startOptions = WatchOptions(showsOffer: false, soundRise: 5)

  let launchID: String
  let notice: NoticeWords
  private(set) var now: Date
  private(set) var isResting = false
  private(set) var spot = 0
  private(set) var liveElsewhere: [Video] = []
  /// When the page first said that the launch had lifted off with no livestream.
  private(set) var liftoffShownAt: Date?

  @ObservationIgnored let model: AppModel
  @ObservationIgnored private let holdsTimers: @MainActor () -> Bool
  @ObservationIgnored private let announce: @MainActor (String) -> Void
  @ObservationIgnored private let wakeLock: WakeLock
  @ObservationIgnored private var announcements = CountdownAnnouncements()
  @ObservationIgnored private var tasks: [Task<Void, Never>] = []
  @ObservationIgnored private var restTimer: Task<Void, Never>?
  @ObservationIgnored private var mover: Task<Void, Never>?
  @ObservationIgnored private var holdsWake = false
  @ObservationIgnored private var isCalledOff = false
  @ObservationIgnored private var isDone = false

  init(
    launchID: String, model: AppModel, holdsTimers: @escaping @MainActor () -> Bool,
    announce: @escaping @MainActor (String) -> Void = { Announcer.post($0) }, wakeLock: WakeLock = .shared
  ) {
    self.launchID = launchID
    self.model = model
    self.holdsTimers = holdsTimers
    self.announce = announce
    self.wakeLock = wakeLock
    now = model.services.time.now
    notice = NoticeWords(time: model.services.time, holdsTimers: holdsTimers)
  }

  func start() {
    guard tasks.isEmpty, !isDone else { return }
    let time = services.time
    let source = services.catalog
    tasks.append(
      Task { [weak self] in
        for await _ in Observations({ source.state }) { self?.judge() }
      }
    )
    tasks.append(
      Task { [weak self] in
        for await event in source.events() { self?.received(event) }
      }
    )
    tasks.append(
      Task { [weak self] in
        while !Task.isCancelled {
          do { try await time.sleep(for: 1) } catch { return }
          self?.tick()
        }
      }
    )
    restart()
  }

  func stop() {
    isDone = true
    for task in tasks { task.cancel() }
    tasks = []
    restTimer?.cancel()
    mover?.cancel()
    setWake(false)
  }

  func pressedWhileAwake() {
    guard !isResting else { return }
    restart()
  }

  func wakeFromRest() {
    guard isResting else { return }
    light()
  }

  func leave() {
    guard !isDone else { return }
    stop()
    model.show(.gallery(focus: .nextLaunch))
  }

  private func tick() {
    now = services.time.now
    judge()
  }

  private func judge() {
    guard !isDone, case .countdown(launchID) = model.screen, let catalog else { return }
    model.refreshNextLaunch()
    now = services.time.now
    refreshLive(in: catalog)
    let isNext = model.nextLaunch.launchID == launchID
    if isNext {
      setWake(model.nextLaunch.startsAutomatically(now: now))
      if let words = announcements.words(for: state, name: title, words: launchWords) { announce(words) }
    }
    if let own = OpeningRules.liveVideos(in: catalog, now: now).first(where: { $0.launchID == launchID }) {
      return begin(own)
    }
    guard isNext else { return hasLiftedOff && !livestreamHasEnded ? showLiftoff() : leave() }
    liftoffShownAt = nil
    let wasCalledOff = isCalledOff
    isCalledOff = state == .calledOff
    if isCalledOff, !wasCalledOff { light() }
  }

  private func showLiftoff() {
    let shownAt = liftoffShownAt ?? now
    if liftoffShownAt == nil {
      liftoffShownAt = now
      announce(CountdownWords.liftoffAloneAnnouncement)
      light()
    }
    if now.timeIntervalSince(shownAt) >= Self.endedSeconds { setWake(false) }
  }

  private func received(_ event: CatalogEvent) {
    guard !isDone, case let .wentLive(videos) = event else { return }
    if let own = videos.first(where: { $0.launchID == launchID }) { return begin(own) }
    guard let newest = videos.first else { return }
    notice.show()
    announce("\(newest.shortName) is live.")
  }

  private func begin(_ video: Video) {
    guard !isDone, case .countdown(launchID) = model.screen else { return }
    stop()
    model.handle(.watch(video, Self.startOptions))
  }

  private func refreshLive(in catalog: Catalog) {
    let others = OpeningRules.liveVideos(in: catalog, now: now).filter { $0.launchID != launchID }
    if others != liveElsewhere { liveElsewhere = others }
    if others.isEmpty { notice.hide() }
  }

  private func setWake(_ wanted: Bool) {
    guard wanted != holdsWake else { return }
    holdsWake = wanted
    if wanted { wakeLock.add(Self.wakeReason) } else { wakeLock.remove(Self.wakeReason) }
    DebugLog.write("wake lock \(wanted ? "on" : "off"): \(Self.wakeReason)")
  }

  func light() {
    isResting = false
    mover?.cancel()
    restart()
  }

  private func restart() {
    restTimer?.cancel()
    let time = services.time
    let seconds = isCalledOff || liftoffShownAt != nil ? Self.endedSeconds : Self.restSeconds
    restTimer = Task { [weak self] in
      do { try await time.sleep(for: seconds) } catch { return }
      guard !Task.isCancelled else { return }
      self?.rest()
    }
  }

  private func rest() {
    guard !isDone, !isResting else { return }
    guard !holdsTimers() else { return restart() }
    isResting = true
    let time = services.time
    mover = Task { [weak self] in
      while !Task.isCancelled {
        do { try await time.sleep(for: Self.moveSeconds) } catch { return }
        self?.moveSpot()
      }
    }
  }

  private func moveSpot() {
    spot = (spot + 1) % Self.spotCount
  }
}
