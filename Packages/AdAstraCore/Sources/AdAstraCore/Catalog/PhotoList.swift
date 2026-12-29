import Foundation
import Observation

/// The photos the Catalog's launches name, and their credits. Any trouble with the file leaves the Catalog as it is.
@MainActor @Observable
public final class PhotoList {
  static let retryAfterSeconds: Double = 300

  private struct Request: Equatable {
    let address: URL
    let named: Set<String>
  }

  /// Nil until a list has been read, saved or new.
  public private(set) var photos: [Photo]?
  public private(set) var hasFailed = false

  @ObservationIgnored private let savedFile: URL
  @ObservationIgnored private let location: CatalogLocation
  @ObservationIgnored private let fetcher: any Fetcher
  @ObservationIgnored private let time: CorrectedTime
  @ObservationIgnored private let reading: @Sendable (Data) throws -> [Photo]
  @ObservationIgnored private var savedRead: Task<Void, Never>?
  @ObservationIgnored private var download: (address: URL, task: Task<Void, Never>)?
  @ObservationIgnored private var answered: Request?
  @ObservationIgnored private var failure: (address: URL, at: Date)?

  init(
    savedFile: URL, location: CatalogLocation, fetcher: any Fetcher, time: CorrectedTime,
    reading: @escaping @Sendable (Data) throws -> [Photo]
  ) {
    self.savedFile = savedFile
    self.location = location
    self.fetcher = fetcher
    self.time = time
    self.reading = reading
  }

  /// The launch's photos in its own order, with nil in the place of an unknown one.
  public func photos(of launch: LaunchEntry) -> [Photo?] {
    launch.photoIDs.map(photo)
  }

  public func photo(_ id: String) -> Photo? {
    photos?.first { $0.id == id }
  }

  func readSaved() {
    savedRead?.cancel()
    savedRead = Task { [weak self, savedFile, reading] in
      let copy = await CatalogReading.read(.file(savedFile), using: reading)
      guard let self, !Task.isCancelled, photos == nil else { return }
      photos = copy
    }
  }

  /// Reads the file once a run, then again when the launches name other photos and one of them is unknown.
  func follow(_ catalog: Catalog) {
    guard let address = catalog.photoList else { return drop() }
    if download?.address != address { cancelDownload() }
    let request = Request(address: address, named: Set(catalog.launches.flatMap(\.photoIDs)))
    guard download == nil, needsReading(request), !isWaitingToRetry(address) else { return }
    download = (address, Task { [weak self] in await self?.fetchAndKeep(request) })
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

  func forgetFailure() {
    failure = nil
    hasFailed = false
  }

  private func drop() {
    stop()
    forgetFailure()
    answered = nil
    if photos != nil { photos = nil }
    try? FileManager.default.removeItem(at: savedFile)
  }

  private func needsReading(_ request: Request) -> Bool {
    guard let answered, answered.address == request.address else { return true }
    return answered.named != request.named && !request.named.isSubset(of: (photos ?? []).map(\.id))
  }

  private func isWaitingToRetry(_ address: URL) -> Bool {
    guard let failure, failure.address == address else { return false }
    return time.now.timeIntervalSince(failure.at) < Self.retryAfterSeconds
  }

  private func fetchAndKeep(_ request: Request) async {
    let file = await CatalogReading.fetch(location.resolve(request.address), using: fetcher, time: time)
    var list: [Photo]?
    if let file { list = await CatalogReading.read(.data(file.data), using: reading) }
    guard !Task.isCancelled else { return }
    download = nil
    guard let file, let list else {
      failure = (request.address, time.now)
      return hasFailed = true
    }
    forgetFailure()
    answered = request
    photos = list
    try? file.data.write(to: savedFile, options: .atomic)
  }
}
