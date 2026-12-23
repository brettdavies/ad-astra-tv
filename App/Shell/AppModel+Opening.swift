import AdAstraCore
import Observation
import SwiftUI

enum OpeningPhase {
  case starting, late, settled
}

extension AppModel {
  static let lateAnswerSeconds: Double = 10

  func start() {
    guard !isStarted else { return }
    isStarted = true
    openedAt = ContinuousClock.now
    DebugLog.write("app opened")
    let catalog = services.catalog
    watchers.append(
      Task { [weak self] in
        for await state in Observations({ catalog.state }) {
          self?.refreshNextLaunch()
          self?.evaluate(state)
        }
      }
    )
    let time = services.time
    watchers.append(
      Task { [weak self] in
        do { try await time.sleep(for: Self.lateAnswerSeconds) } catch { return }
        self?.lateWindowEnded()
      }
    )
    catalog.start()
  }

  func pressed() {
    viewerActed = true
  }

  func handle(url: URL) {
    guard let link = DeepLink(url: url) else { return }
    pendingLink = link
    evaluate(services.catalog.state)
  }

  func scenePhaseChanged(_ scenePhase: ScenePhase) {
    switch scenePhase {
    case .background:
      wasInBackground = true
      returning?.cancel()
      returning = nil
      multiview?.scenePhaseChanged(scenePhase)
      forwardWhileUnmounted(scenePhase)
    case .active where wasInBackground:
      wasInBackground = false
      forwardWhileUnmounted(scenePhase)
      actedWhileReturning = false
      let catalog = services.catalog
      returning = Task { [weak self] in
        await catalog.refresh()
        guard !Task.isCancelled else { return }
        self?.finishReturning()
      }
    default:
      break
    }
  }

  var isReturning: Bool { wasInBackground || returning != nil }

  private func forwardWhileUnmounted(_ scenePhase: ScenePhase) {
    guard openingStill != nil, case let .player(model, _) = screen else { return }
    model.scenePhaseChanged(scenePhase)
  }

  private func lateWindowEnded() {
    lateWindowIsOpen = false
    if phase == .late { phase = .settled }
    if pendingLink != nil { evaluate(services.catalog.state) }
  }

  func evaluate(_ state: CatalogState) {
    switch (phase, state) {
    case (_, .waiting):
      break
    case let (.starting, .ready(catalog, freshness)):
      phase = freshness == .fresh ? .settled : .late
      decide(catalog, waitsForFresh: freshness == .saved, reopens: false)
    case let (.starting, .noConnection(saved)):
      phase = .late
      openOffline(with: saved)
    case (.starting, .unavailable):
      showTrouble()
    case (_, .noConnection), (_, .unavailable):
      stopWaiting(for: state)
    case let (.late, .ready(catalog, .fresh)):
      let reopens = !viewerActed
      phase = .settled
      if isReturning, pendingLink != nil { break }
      decide(catalog, waitsForFresh: false, reopens: reopens)
    case let (_, .ready(catalog, freshness)):
      guard pendingLink != nil || screen.isTrouble, !isReturning else { break }
      decide(catalog, waitsForFresh: freshness == .saved && phase != .settled, reopens: false)
    }
  }

  private func stopWaiting(for state: CatalogState) {
    guard case .opening = screen else {
      if !(screen.isTrouble && lateWindowIsOpen) { pendingLink = nil }
      return
    }
    if case let .noConnection(saved) = state { openOffline(with: saved) } else { showTrouble() }
  }

  private func showTrouble() {
    phase = lateWindowIsOpen ? .late : .settled
    if !lateWindowIsOpen { pendingLink = nil }
    setScreen(.trouble)
  }

  private func openOffline(with saved: Catalog?) {
    guard let saved else { return showTrouble() }
    let link = pendingLink
    pendingLink = nil
    if let link, let landing = landing(for: link, in: saved, now: services.time.now) {
      perform(landing)
    } else {
      show(.gallery(focus: nil))
    }
  }

  func decide(_ catalog: Catalog, waitsForFresh: Bool = false, reopens: Bool = false) {
    let now = services.time.now
    if let link = pendingLink {
      if let landing = landing(for: link, in: catalog, now: now) {
        pendingLink = nil
        perform(landing)
        return
      }
      if waitsForFresh { return }
      pendingLink = nil
      perform(.rules(openingRules(in: catalog, now: now)))
      return
    }
    switch screen {
    case .opening: break
    case .trouble where reopens: break
    case .trouble: return show(.gallery(focus: nil))
    case .gallery where reopens: break
    default: return
    }
    perform(.rules(openingRules(in: catalog, now: now)))
  }

  private func openingRules(in catalog: Catalog, now: Date) -> Opening {
    OpeningRules.opening(in: catalog, now: now, remembered: services.preferences.multiviewMode)
  }

  enum Landing {
    case rules(Opening)
    case watch(Video, showsStill: Bool)
    case multiview(soundOn: String)
    case countdown(String)
  }

  func landing(for link: DeepLink, in catalog: Catalog, now: Date) -> Landing? {
    let playable = VideoList.videos(in: catalog, filters: VideoFilters(), now: now)
    switch link {
    case .open:
      return .rules(openingRules(in: catalog, now: now))
    case let .play(id):
      guard let video = playable.first(where: { $0.id == id }) else { return nil }
      guard video.isLive else { return .watch(video, showsStill: false) }
      return playable.filter(\.isLive).count > 1 ? .multiview(soundOn: id) : .watch(video, showsStill: true)
    case let .video(id):
      return playable.first { $0.id == id }.map { .watch($0, showsStill: $0.isLive) }
    case let .countdown(launchID):
      return catalog.launches.contains { $0.id == launchID } ? .countdown(launchID) : nil
    }
  }

  func perform(_ landing: Landing) {
    switch landing {
    case .rules(.gallery):
      if case .gallery = screen { return }
      show(.gallery(focus: nil))
    case let .rules(.player(video)), .watch(let video, showsStill: true):
      open(video, options: WatchOptions(), origin: .gallery, showsStill: true)
    case .watch(let video, showsStill: false):
      open(video, options: WatchOptions(), origin: .gallery, showsStill: false)
    case let .rules(.multiview(videos)):
      showMultiview(.live(soundOn: videos[0].id), showsStill: true)
    case let .multiview(id):
      showMultiview(.live(soundOn: id), showsStill: true)
    case let .countdown(launchID):
      show(.countdown(launchID: launchID))
    }
  }
}
