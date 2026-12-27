import AdAstraCore
import Foundation

extension AppModel {
  static let nextLaunchTickSeconds: Double = 1

  func hold(linkedLaunch id: String) {
    linkedLaunch = id
    refreshNextLaunch()
  }

  func refreshNextLaunch() {
    guard let stored = services.catalog.state.catalog else { return }
    let catalog = holdingLinkedLaunch(in: stored)
    let now = services.time.now
    let calendar = Calendar.autoupdatingCurrent
    let launches = services.launches
    var next = nextLaunch
    let before = next.launchID
    next.update(catalog: catalog, file: before.flatMap { launches.launchFile($0) }, now: now, calendar: calendar)
    noteEnding(of: before, in: next, now: now)
    launchFiles.expire(now: now)
    for id in launchFiles.endedIDs where id != next.launchID {
      guard let file = launches.launchFile(id) else { continue }
      next.update(catalog: catalog, file: file, now: now, calendar: calendar)
    }
    if next.awaitsFile, !nextLaunch.awaitsFile, let id = next.launchID, let address = launchFiles.address(of: id) {
      launches.readAgain(launch: id, at: address)
    }
    adopt(nextLaunch: next, text: buttonText(of: next, now: now, calendar: calendar))
    launchFiles.sync(to: wantedFiles(for: next, in: catalog, now: now, calendar: calendar), store: launches)
    keepTickingWhileKnown()
  }

  func releaseLaunchFiles() {
    isTickingNextLaunch = false
    launchFiles.releaseAll(store: services.launches)
  }

  /// A launch named by a link stays the app's while its countdown is shown, even when a sooner one is listed.
  private func holdingLinkedLaunch(in catalog: Catalog) -> Catalog {
    guard let id = linkedLaunch else { return catalog }
    guard case .countdown(id) = screen, let time = catalog.launches.first(where: { $0.id == id })?.plannedLiftoffAt else {
      linkedLaunch = nil
      return catalog
    }
    var held = catalog
    held.launches = catalog.launches.filter { $0.id == id || $0.plannedLiftoffAt.map { $0 > time } ?? true }
    return held
  }

  private var knowsALaunch: Bool {
    nextLaunch.launchID != nil || !launchFiles.endedIDs.isEmpty
  }

  private func buttonText(of next: NextLaunch, now: Date, calendar: Calendar) -> String? {
    switch next.state(now: now, calendar: calendar) {
    case .none, .passed: nil
    default: next.buttonText(now: now, calendar: calendar, words: services.launchWords(for: next.launchID))
    }
  }

  private func noteEnding(of before: String?, in next: NextLaunch, now: Date) {
    guard let before, next.launchID != before, let file = services.launches.launchFile(before),
          file.status == .liftedOff || file.status == .scrubbed,
          let address = launchFiles.address(of: before)
    else { return }
    launchFiles.noteEnded(before, address: address, at: now)
  }

  private func wantedFiles(
    for next: NextLaunch, in catalog: Catalog, now: Date, calendar: Calendar
  ) -> [String: URL] {
    var wanted = launchFiles.endedAddresses
    guard let id = next.launchID, let entry = catalog.launches.first(where: { $0.id == id }),
          let address = entry.url
    else { return wanted }
    let isOpen = if case .countdown(id) = screen { true } else { false }
    let needed = CountdownFileRules.isNeeded(
      state: next.state(now: now, calendar: calendar), manifestHasTime: entry.plannedLiftoffAt != nil, isOpen: isOpen,
      now: now
    )
    if needed { wanted[id] = address }
    return wanted
  }

  private func keepTickingWhileKnown() {
    guard !isTickingNextLaunch, knowsALaunch else { return }
    isTickingNextLaunch = true
    let time = services.time
    watchers.append(
      Task { [weak self] in
        while !Task.isCancelled {
          do { try await time.sleep(for: Self.nextLaunchTickSeconds) } catch { return }
          guard let self, !Task.isCancelled else { return }
          refreshNextLaunch()
          guard knowsALaunch else {
            isTickingNextLaunch = false
            return
          }
        }
      }
    )
  }
}
