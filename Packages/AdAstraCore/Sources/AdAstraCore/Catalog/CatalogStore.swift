import Foundation
import Observation

@MainActor @Observable
public final class CatalogStore {
  public static let savedFileName = "catalog.json"
  public static let savedHistoryFolder = "history"
  public static let savedPhotosName = "photos.json"
  public static let savedCopyAfterSeconds: Double = 3
  public static let refreshRange: ClosedRange<Int> = 10 ... 900
  public static let retrySeconds: Double = 30

  public private(set) var state: CatalogState = .waiting
  public let photos: PhotoList

  @ObservationIgnored private let location: CatalogLocation
  @ObservationIgnored private let reading: @Sendable (Data) throws -> Catalog
  @ObservationIgnored private let merging: @Sendable (Catalog, Catalog?) -> Catalog
  @ObservationIgnored private let fetcher: any Fetcher
  @ObservationIgnored private let time: CorrectedTime
  @ObservationIgnored private let reachability: any Reachability
  @ObservationIgnored private let savedFile: URL
  @ObservationIgnored private let history: HistoryFile
  @ObservationIgnored private var current: Catalog?
  @ObservationIgnored private var manifest: Catalog? { didSet { manifestVersion += 1 } }
  @ObservationIgnored private var manifestVersion = 0
  @ObservationIgnored private var baseline = EventBaseline()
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
      reading: { try decoder.decode($0) }, readingPhotos: { try decoder.decodePhotos($0) }
    )
  }

  init(
    location: CatalogLocation, fetcher: any Fetcher, time: CorrectedTime,
    reachability: any Reachability, folder: URL, reading: @escaping @Sendable (Data) throws -> Catalog,
    readingPhotos: @escaping @Sendable (Data) throws -> [Photo] = { _ in [] },
    merging: @escaping @Sendable (Catalog, Catalog?) -> Catalog = CatalogMerge.merged
  ) {
    self.location = location
    self.reading = reading
    self.merging = merging
    self.fetcher = fetcher
    self.time = time
    self.reachability = reachability
    savedFile = folder.appending(path: Self.savedFileName)
    history = HistoryFile(
      folder: folder.appending(path: Self.savedHistoryFolder), location: location, fetcher: fetcher, time: time,
      reading: reading
    )
    photos = PhotoList(
      savedFile: folder.appending(path: Self.savedPhotosName), location: location, fetcher: fetcher, time: time,
      reading: readingPhotos
    )
    history.onChange = { [weak self] in Task { await self?.historyChanged() } }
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
      let copy = await CatalogReading.read(.file(savedFile), using: reading)
      guard !Task.isCancelled else { return }
      await self?.finishSavedRead(copy, startedAt: startedAt)
    }
    history.readSaved()
    photos.readSaved()
    if reachability.isOnline { run() } else { goOffline() }
  }

  public func stop() {
    loop?.cancel()
    watcher?.cancel()
    savedRead?.cancel()
    savedCopyTimer?.cancel()
    history.stop()
    photos.stop()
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

  /// For a page that lacks the photo list: asks for it now, not when the wait after a failure ends.
  public func readPhotosAgain() async {
    photos.forgetFailure()
    await refresh()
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
    history.cancelDownload()
    photos.cancelDownload()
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
    let file = await CatalogReading.fetch(location.resolve(location.manifestURL), using: fetcher, time: time)
    guard !Task.isCancelled else { return Self.retrySeconds }
    if let file, let lists = await readAndMerge(file.data) {
      guard !Task.isCancelled else { return Self.retrySeconds }
      if let serverDate = file.serverDate { time.observe(serverDate: serverDate) }
      accept(lists.list, shown: lists.shown, from: file.data)
      return delay(after: lists.list)
    }
    if !savedReadDone { await savedRead?.value }
    guard !Task.isCancelled else { return Self.retrySeconds }
    fallBack()
    return current.map(delay(after:)) ?? Self.retrySeconds
  }

  private func readAndMerge(_ data: Data) async -> (list: Catalog, shown: Catalog)? {
    guard let list = await CatalogReading.read(.data(data), using: reading) else { return nil }
    return await merged(list)
  }

  private func finishSavedRead(_ copy: Catalog?, startedAt: Date) async {
    var saved: (list: Catalog, shown: Catalog)?
    if current == nil, let copy { saved = await merged(copy) }
    guard !Task.isCancelled else { return }
    savedReadDone = true
    if current == nil, let saved {
      manifest = saved.list
      current = saved.shown
    }
    if isOffline {
      if state == .waiting { state = .noConnection(current) }
      return
    }
    guard current != nil, state == .waiting else { return }
    armSavedCopyTimer(startedAt: startedAt)
  }

  private func armSavedCopyTimer(startedAt: Date) {
    let time = time
    let remaining = max(0, Self.savedCopyAfterSeconds - time.now.timeIntervalSince(startedAt))
    savedCopyTimer = Task { [weak self] in
      do { try await time.sleep(for: remaining) } catch { return }
      self?.publishSavedCopyIfWaiting()
    }
  }

  private func publishSavedCopyIfWaiting() {
    if state == .waiting, let current { state = .ready(current, .saved) }
  }

  private func accept(_ list: Catalog, shown: Catalog, from data: Data) {
    savedCopyTimer?.cancel()
    try? FileManager.default.createDirectory(
      at: savedFile.deletingLastPathComponent(), withIntermediateDirectories: true
    )
    try? data.write(to: savedFile, options: .atomic)
    manifest = list
    current = shown
    announce(shown, complete: isComplete(list))
    state = .ready(shown, .fresh)
    history.follow(list.history)
    photos.follow(list)
  }

  private func fallBack() {
    savedCopyTimer?.cancel()
    guard let current else {
      state = .unavailable
      return
    }
    state = .ready(current, .saved)
  }

  private func historyChanged() async {
    guard let lists = await merged(), watcher != nil else { return }
    current = lists.shown
    switch state {
    case let .ready(_, freshness): state = .ready(lists.shown, freshness)
    case .noConnection(.some): state = .noConnection(lists.shown)
    case .waiting, .noConnection(nil), .unavailable: break
    }
    if baseline.hasFresh { announce(lists.shown, complete: isComplete(lists.list)) }
  }

  private func isComplete(_ list: Catalog) -> Bool {
    guard let address = list.history else { return true }
    return CatalogDecoder.historyFileName(of: address) == history.loaded?.name
  }

  private func announce(_ shown: Catalog, complete: Bool) {
    for event in baseline.advance(to: shown, complete: complete) {
      for listener in listeners.values { listener.yield(event) }
    }
  }

  private func merged(_ fixed: Catalog? = nil) async -> (list: Catalog, shown: Catalog)? {
    while !Task.isCancelled, let list = fixed ?? manifest {
      let seen = manifestVersion + history.version
      guard list.history != nil, let older = history.loaded?.catalog else { return (list, list) }
      let shown = await Self.merge(list, older, using: merging)
      if seen == manifestVersion + history.version { return (list, shown) }
    }
    return nil
  }

  @concurrent
  private nonisolated static func merge(
    _ list: Catalog, _ older: Catalog, using merging: @Sendable (Catalog, Catalog?) -> Catalog
  ) async -> Catalog {
    merging(list, older)
  }

  private func delay(after catalog: Catalog) -> Double {
    Double(min(max(catalog.refreshSeconds, Self.refreshRange.lowerBound), Self.refreshRange.upperBound))
  }
}
