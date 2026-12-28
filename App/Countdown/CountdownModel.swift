import AdAstraCore
import Foundation
import Observation

@MainActor @Observable
final class CountdownModel {
  /// How long each picture stays.
  static let pictureSeconds: Double = {
    #if DEBUG
    if let set = ProcessInfo.processInfo.environment["PICTURE_AFTER"].flatMap(Double.init) { return set }
    #endif
    return 90
  }()

  /// How long the TV stays awake once the page says that the launch has lifted off with no livestream.
  static let endedSeconds: Double = 300
  static let wakeReason = "countdown"
  static let startOptions = WatchOptions(showsOffer: false, soundRise: 5)

  let launchID: String
  let notice: NoticeWords
  private(set) var now: Date
  /// The pictures the page shows one after the other.
  private(set) var pictures: [Video] = []
  /// The one whose turn it is.
  private(set) var picture: Video?
  /// The one on screen, which trails `picture` while the next one loads.
  var shownPicture: Video?
  private(set) var liveElsewhere: [Video] = []
  /// When the page first said that the launch had lifted off with no livestream.
  private(set) var liftoffShownAt: Date?

  @ObservationIgnored let model: AppModel
  @ObservationIgnored private let announce: @MainActor (String) -> Void
  @ObservationIgnored private let wakeLock: WakeLock
  @ObservationIgnored private var announcements = CountdownAnnouncements()
  @ObservationIgnored private var tasks: [Task<Void, Never>] = []
  @ObservationIgnored private var holdsWake = false
  @ObservationIgnored private var isDone = false

  init(
    launchID: String, model: AppModel, holdsTimers: @escaping @MainActor () -> Bool,
    announce: @escaping @MainActor (String) -> Void = { Announcer.post($0) }, wakeLock: WakeLock = .shared
  ) {
    self.launchID = launchID
    self.model = model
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
        for await _ in Observations({ source.state }) {
          self?.updatePictures()
          self?.judge()
        }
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
    tasks.append(
      Task { [weak self] in
        while !Task.isCancelled {
          do { try await time.sleep(for: Self.pictureSeconds) } catch { return }
          self?.showNextPicture()
        }
      }
    )
  }

  func stop() {
    isDone = true
    for task in tasks { task.cancel() }
    tasks = []
    setWake(false)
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
  }

  private func showLiftoff() {
    let shownAt = liftoffShownAt ?? now
    if liftoffShownAt == nil {
      liftoffShownAt = now
      announce(CountdownWords.liftoffAloneAnnouncement)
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

  /// A newer list leaves the picture on screen alone, unless that picture is no longer in it.
  private func updatePictures() {
    guard let catalog else { return }
    pictures = LaunchPicture.turn(for: launchID, in: catalog)
    let current = shownPicture ?? picture
    if let current, LaunchPicture.isAvailable(current.id, for: launchID, in: catalog) { return }
    if picture?.id == current?.id { picture = pictures.first } else { showNextPicture() }
  }

  private func showNextPicture() {
    let place = pictures.firstIndex { $0.id == picture?.id }
    picture = place.map { pictures[($0 + 1) % pictures.count] } ?? pictures.first
  }
}
