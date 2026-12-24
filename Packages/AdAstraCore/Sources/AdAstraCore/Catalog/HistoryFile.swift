import Foundation

struct LoadedHistory: Sendable, Equatable {
  let name: String
  let catalog: Catalog
}

@MainActor
final class HistoryFile {
  static let retryAfterSeconds: Double = 300

  private(set) var loaded: LoadedHistory? { didSet { version += 1 } }
  private(set) var version = 0
  var onChange: (@MainActor () -> Void)?

  private let folder: URL
  private let location: CatalogLocation
  private let fetcher: any Fetcher
  private let time: CorrectedTime
  private let reading: @Sendable (Data) throws -> Catalog
  private var savedRead: Task<Void, Never>?
  private var download: (name: String, task: Task<Void, Never>)?
  private var failure: (name: String, at: Date)?

  init(
    folder: URL, location: CatalogLocation, fetcher: any Fetcher, time: CorrectedTime,
    reading: @escaping @Sendable (Data) throws -> Catalog
  ) {
    self.folder = folder
    self.location = location
    self.fetcher = fetcher
    self.time = time
    self.reading = reading
  }

  func readSaved() {
    savedRead?.cancel()
    savedRead = Task { [weak self, folder, reading] in
      let copy = await Self.readSavedFile(in: folder, using: reading)
      guard let self, !Task.isCancelled, let copy, loaded == nil else { return }
      loaded = copy
      onChange?()
    }
  }

  func follow(_ address: URL?) {
    guard let address, let name = CatalogDecoder.historyFileName(of: address) else { return drop() }
    if download?.name != name { cancelDownload() }
    guard loaded?.name != name, download?.name != name, !isWaitingToRetry(name) else { return }
    download = (name, Task { [weak self] in await self?.fetchAndKeep(address, name: name) })
  }

  func cancelDownload() {
    download?.task.cancel()
    download = nil
  }

  func stop() {
    savedRead?.cancel()
    savedRead = nil
    cancelDownload()
  }

  private func drop() {
    stop()
    failure = nil
    if loaded != nil { loaded = nil }
    if FileManager.default.fileExists(atPath: folder.path) { try? FileManager.default.removeItem(at: folder) }
  }

  private func isWaitingToRetry(_ name: String) -> Bool {
    guard let failure, failure.name == name else { return false }
    return time.now.timeIntervalSince(failure.at) < Self.retryAfterSeconds
  }

  private func fetchAndKeep(_ address: URL, name: String) async {
    await savedRead?.value
    guard !Task.isCancelled else { return }
    guard loaded?.name != name else { return download = nil }
    let file = await CatalogReading.fetch(location.resolve(address), using: fetcher, time: time)
    var catalog: Catalog?
    if let file { catalog = await CatalogReading.catalog(from: .data(file.data), using: reading) }
    guard !Task.isCancelled else { return }
    download = nil
    guard let file, let catalog else { return failure = (name, time.now) }
    failure = nil
    save(file.data, as: name)
    loaded = LoadedHistory(name: name, catalog: catalog)
    onChange?()
  }

  private func save(_ data: Data, as name: String) {
    let files = FileManager.default
    try? files.createDirectory(at: folder, withIntermediateDirectories: true)
    guard (try? data.write(to: folder.appending(path: name), options: .atomic)) != nil else { return }
    for other in (try? files.contentsOfDirectory(atPath: folder.path)) ?? [] where other != name {
      try? files.removeItem(at: folder.appending(path: other))
    }
  }

  @concurrent
  private nonisolated static func readSavedFile(
    in folder: URL, using reading: @Sendable (Data) throws -> Catalog
  ) async -> LoadedHistory? {
    let names = ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted()
    for name in names where CatalogDecoder.isHistoryFileName(name) {
      if let catalog = await CatalogReading.catalog(from: .file(folder.appending(path: name)), using: reading) {
        return LoadedHistory(name: name, catalog: catalog)
      }
    }
    return nil
  }
}
