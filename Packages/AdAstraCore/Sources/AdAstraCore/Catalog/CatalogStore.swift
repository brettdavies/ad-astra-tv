import Foundation
import Observation

@MainActor @Observable
public final class CatalogStore {
  public static let savedFileName = "catalog.json"
  public static let savedCopyAfterSeconds: Double = 3
  public static let requestLimitSeconds: Double = 10
  public static let refreshRange: ClosedRange<Int> = 10...900
  public static let retrySeconds: Double = 30

  public private(set) var state: CatalogState = .waiting

  @ObservationIgnored private let location: CatalogLocation
  @ObservationIgnored private let decoder: CatalogDecoder
  @ObservationIgnored private let fetcher: any Fetcher
  @ObservationIgnored private let time: CorrectedTime
  @ObservationIgnored private let reachability: any Reachability
  @ObservationIgnored private let savedFile: URL
  @ObservationIgnored private var saved: Catalog?
  @ObservationIgnored private var current: Catalog?
  @ObservationIgnored private var lastFresh: Catalog?
  @ObservationIgnored private var loop: Task<Void, Never>?
  @ObservationIgnored private var watcher: Task<Void, Never>?
  @ObservationIgnored private var listeners: [UUID: AsyncStream<CatalogEvent>.Continuation] = [:]

  public init(
    location: CatalogLocation, isDebug: Bool, fetcher: any Fetcher, time: CorrectedTime,
    reachability: any Reachability, folder: URL
  ) {
    self.location = location
    decoder = CatalogDecoder(hosts: location.streamHosts(isDebug: isDebug))
    self.fetcher = fetcher
    self.time = time
    self.reachability = reachability
    savedFile = folder.appending(path: Self.savedFileName)
  }

  public func start() {
    guard watcher == nil else { return }
    saved = (try? Data(contentsOf: savedFile)).flatMap { try? decoder.decode($0) }
    current = saved
    let changes = reachability.changes()
    watcher = Task { [weak self] in
      for await isOnline in changes {
        guard let self else { return }
        if isOnline { self.run(startup: false) } else { self.goOffline() }
      }
    }
    if reachability.isOnline { run(startup: true) } else { goOffline() }
  }

  public func stop() {
    loop?.cancel()
    watcher?.cancel()
    loop = nil
    watcher = nil
    for listener in listeners.values { listener.finish() }
    listeners = [:]
  }

  public func refresh() {
    guard watcher != nil, reachability.isOnline else { return }
    run(startup: false)
  }

  public func events() -> AsyncStream<CatalogEvent> {
    AsyncStream { continuation in
      let id = UUID()
      listeners[id] = continuation
      continuation.onTermination = { [weak self] _ in
        Task { @MainActor in self?.listeners[id] = nil }
      }
    }
  }

  private func goOffline() {
    loop?.cancel()
    loop = nil
    state = .noConnection(current)
  }

  private func run(startup: Bool) {
    loop?.cancel()
    let time = time
    loop = Task { [weak self] in
      var isStartup = startup
      while !Task.isCancelled {
        guard let delay = await self?.attempt(startup: isStartup) else { return }
        isStartup = false
        do { try await time.sleep(for: delay) } catch { return }
      }
    }
  }

  private func attempt(startup: Bool) async -> Double {
    let early = startup ? publishSavedCopyAfterWaiting() : nil
    let file = await fetchManifest()
    early?.cancel()
    guard !Task.isCancelled else { return Self.retrySeconds }
    if let file {
      if let catalog = try? decoder.decode(file.data) {
        if let serverDate = file.serverDate { time.observe(serverDate: serverDate) }
        accept(catalog, from: file.data)
        return delay(after: catalog)
      }
    }
    fallBack()
    return current.map(delay(after:)) ?? Self.retrySeconds
  }

  private func publishSavedCopyAfterWaiting() -> Task<Void, Never>? {
    guard let saved else { return nil }
    let time = time
    return Task { [weak self] in
      do { try await time.sleep(for: Self.savedCopyAfterSeconds) } catch { return }
      self?.publishSavedCopyIfWaiting(saved)
    }
  }

  private func publishSavedCopyIfWaiting(_ copy: Catalog) {
    if state == .waiting { state = .ready(copy, .saved) }
  }

  private func fetchManifest() async -> FetchedFile? {
    let fetcher = fetcher
    let time = time
    let url = location.resolve(location.manifestURL)
    return await withTaskGroup(of: FetchedFile?.self) { group in
      group.addTask { try? await fetcher.fetch(url) }
      group.addTask {
        try? await time.sleep(for: Self.requestLimitSeconds)
        return nil
      }
      let first = await group.next() ?? nil
      group.cancelAll()
      return first
    }
  }

  private func accept(_ catalog: Catalog, from data: Data) {
    try? FileManager.default.createDirectory(
      at: savedFile.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? data.write(to: savedFile, options: .atomic)
    if let previous = lastFresh {
      for event in CatalogEvent.changes(from: previous, to: catalog) {
        for listener in listeners.values { listener.yield(event) }
      }
    }
    lastFresh = catalog
    current = catalog
    state = .ready(catalog, .fresh)
  }

  private func fallBack() {
    guard let current else {
      state = .unavailable
      return
    }
    state = .ready(current, .saved)
  }

  private func delay(after catalog: Catalog) -> Double {
    Double(min(max(catalog.refreshSeconds, Self.refreshRange.lowerBound), Self.refreshRange.upperBound))
  }
}
