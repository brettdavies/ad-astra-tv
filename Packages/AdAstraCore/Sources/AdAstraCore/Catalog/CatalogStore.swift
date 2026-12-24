import Foundation
import Observation

@MainActor @Observable
public final class CatalogStore {
  public static let savedFileName = "catalog.json"
  public static let savedCopyAfterSeconds: Double = 3
  public static let refreshRange: ClosedRange<Int> = 10 ... 900
  public static let retrySeconds: Double = 30

  public private(set) var state: CatalogState = .waiting

  @ObservationIgnored private let location: CatalogLocation
  @ObservationIgnored private let reading: @Sendable (Data) throws -> Catalog
  @ObservationIgnored private let fetcher: any Fetcher
  @ObservationIgnored private let time: CorrectedTime
  @ObservationIgnored private let reachability: any Reachability
  @ObservationIgnored private let savedFile: URL
  @ObservationIgnored private var current: Catalog?
  @ObservationIgnored private var lastFresh: Catalog?
  @ObservationIgnored private var loop: Task<Void, Never>?
  @ObservationIgnored private var watcher: Task<Void, Never>?
  @ObservationIgnored private var savedRead: Task<Void, Never>?
  @ObservationIgnored private var savedReadDone = false
  @ObservationIgnored private var isOffline = false
  @ObservationIgnored private var savedCopyTimer: Task<Void, Never>?
  @ObservationIgnored private var waiting: [AsyncStream<Void>.Continuation] = []
  @ObservationIgnored private var listeners: [UUID: AsyncStream<CatalogEvent>.Continuation] = [:]

  public convenience init(
    location: CatalogLocation, isDebug: Bool, fetcher: any Fetcher, time: CorrectedTime,
    reachability: any Reachability, folder: URL
  ) {
    let decoder = CatalogDecoder(hosts: location.streamHosts(isDebug: isDebug))
    self.init(
      location: location, fetcher: fetcher, time: time, reachability: reachability, folder: folder,
      reading: { try decoder.decode($0) }
    )
  }

  init(
    location: CatalogLocation, fetcher: any Fetcher, time: CorrectedTime,
    reachability: any Reachability, folder: URL, reading: @escaping @Sendable (Data) throws -> Catalog
  ) {
    self.location = location
    self.reading = reading
    self.fetcher = fetcher
    self.time = time
    self.reachability = reachability
    savedFile = folder.appending(path: Self.savedFileName)
  }

  public func start() {
    guard watcher == nil else { return }
    let startedAt = time.now
    savedReadDone = false
    let changes = reachability.changes()
    watcher = Task { [weak self] in
      for await isOnline in changes {
        guard let self else { return }
        if isOnline { run() } else { goOffline() }
      }
    }
    savedRead = Task { [weak self, savedFile, reading] in
      let copy = await Self.catalog(from: .file(savedFile), using: reading)
      guard !Task.isCancelled else { return }
      self?.finishSavedRead(copy, startedAt: startedAt)
    }
    if reachability.isOnline { run() } else { goOffline() }
  }

  public func stop() {
    loop?.cancel()
    watcher?.cancel()
    savedRead?.cancel()
    savedCopyTimer?.cancel()
    loop = nil
    watcher = nil
    savedRead = nil
    finishWaiting()
    for listener in listeners.values { listener.finish() }
    listeners = [:]
  }

  public func refresh() async {
    guard watcher != nil, reachability.isOnline else { return }
    let (finished, signal) = AsyncStream.makeStream(of: Void.self)
    waiting.append(signal)
    run()
    for await _ in finished {}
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
    savedCopyTimer?.cancel()
    loop = nil
    finishWaiting()
    isOffline = true
    if savedReadDone || current != nil { state = .noConnection(current) }
  }

  private func run() {
    isOffline = false
    loop?.cancel()
    let time = time
    loop = Task { [weak self] in
      while !Task.isCancelled {
        guard let delay = await self?.attempt(), !Task.isCancelled else { return }
        self?.finishWaiting()
        do { try await time.sleep(for: delay) } catch { return }
      }
    }
  }

  /// A cancelled loop leaves `waiting` to whatever cancelled it: the next `run()`, `stop()`, or `goOffline()`.
  private func finishWaiting() {
    let signals = waiting
    waiting = []
    for signal in signals { signal.finish() }
  }

  private func attempt() async -> Double {
    let file = await fetchManifest()
    guard !Task.isCancelled else { return Self.retrySeconds }
    if let file, let catalog = await Self.catalog(from: .data(file.data), using: reading) {
      guard !Task.isCancelled else { return Self.retrySeconds }
      if let serverDate = file.serverDate { time.observe(serverDate: serverDate) }
      accept(catalog, from: file.data)
      return delay(after: catalog)
    }
    if !savedReadDone { await savedRead?.value }
    guard !Task.isCancelled else { return Self.retrySeconds }
    fallBack()
    return current.map(delay(after:)) ?? Self.retrySeconds
  }

  private func finishSavedRead(_ copy: Catalog?, startedAt: Date) {
    savedReadDone = true
    if current == nil { current = copy }
    if isOffline {
      if state == .waiting { state = .noConnection(current) }
      return
    }
    guard let copy, state == .waiting else { return }
    armSavedCopyTimer(copy, startedAt: startedAt)
  }

  private func armSavedCopyTimer(_ copy: Catalog, startedAt: Date) {
    let time = time
    let remaining = max(0, Self.savedCopyAfterSeconds - time.now.timeIntervalSince(startedAt))
    savedCopyTimer = Task { [weak self] in
      do { try await time.sleep(for: remaining) } catch { return }
      self?.publishSavedCopyIfWaiting(copy)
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
        try? await time.sleep(for: URLSessionFetcher.timeoutSeconds)
        return nil
      }
      let first = await group.next() ?? nil
      group.cancelAll()
      return first
    }
  }

  private func accept(_ catalog: Catalog, from data: Data) {
    savedCopyTimer?.cancel()
    try? FileManager.default.createDirectory(
      at: savedFile.deletingLastPathComponent(), withIntermediateDirectories: true
    )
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
    savedCopyTimer?.cancel()
    guard let current else {
      state = .unavailable
      return
    }
    state = .ready(current, .saved)
  }

  private enum Source: Sendable {
    case file(URL)
    case data(Data)
  }

  @concurrent
  private nonisolated static func catalog(
    from source: Source, using reading: @Sendable (Data) throws -> Catalog
  ) async -> Catalog? {
    switch source {
    case let .file(url): (try? Data(contentsOf: url)).flatMap { try? reading($0) }
    case let .data(data): try? reading(data)
    }
  }

  private func delay(after catalog: Catalog) -> Double {
    Double(min(max(catalog.refreshSeconds, Self.refreshRange.lowerBound), Self.refreshRange.upperBound))
  }
}
