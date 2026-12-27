import Foundation
import Observation

@MainActor @Observable
public final class LaunchStore {
  public static let slowRetrySeconds: Double = 30
  public static let failuresBeforeSlowing = 3
  public static let firstRetrySeconds = Double(LaunchFile.refreshRange.lowerBound)

  private enum Key: Hashable {
    case launch(String)
    case moments(String)
  }

  private enum Outcome {
    case failed, done
    case again(after: Double)
  }

  private var launchFiles: [String: LaunchFile] = [:]
  private var momentsFiles: [String: MomentsFile] = [:]
  @ObservationIgnored private var requests: [Key: Int] = [:]
  @ObservationIgnored private var loops: [Key: Task<Void, Never>] = [:]
  @ObservationIgnored private let location: CatalogLocation
  @ObservationIgnored private let fetcher: any Fetcher
  @ObservationIgnored private let time: CorrectedTime

  public init(location: CatalogLocation, fetcher: any Fetcher, time: CorrectedTime) {
    self.location = location
    self.fetcher = fetcher
    self.time = time
  }

  isolated deinit {
    for loop in loops.values { loop.cancel() }
  }

  public func launchFile(_ id: String) -> LaunchFile? { launchFiles[id] }
  public func momentsFile(_ videoID: String) -> MomentsFile? { momentsFiles[videoID] }

  public func request(launch id: String, at url: URL) { request(.launch(id), at: url) }

  /// Reads a requested file now instead of at its next refresh. The one already read stays until then.
  public func readAgain(launch id: String, at url: URL) {
    let key = Key.launch(id)
    guard let loop = loops[key] else { return }
    loop.cancel()
    loops[key] = read(key, from: location.resolve(url))
  }

  public func release(launch id: String) { release(.launch(id)) }
  public func request(moments videoID: String, at url: URL) { request(.moments(videoID), at: url) }
  public func release(moments videoID: String) { release(.moments(videoID)) }

  private func request(_ key: Key, at url: URL) {
    requests[key, default: 0] += 1
    guard loops[key] == nil else { return }
    loops[key] = read(key, from: location.resolve(url))
  }

  private func release(_ key: Key) {
    guard let count = requests[key] else { return }
    guard count == 1 else {
      requests[key] = count - 1
      return
    }
    requests[key] = nil
    loops.removeValue(forKey: key)?.cancel()
    switch key {
    case let .launch(id): launchFiles[id] = nil
    case let .moments(id): momentsFiles[id] = nil
    }
  }

  private func read(_ key: Key, from address: URL) -> Task<Void, Never> {
    let time = time
    return Task { [weak self] in
      var failures = 0
      var normal = Self.firstRetrySeconds
      while !Task.isCancelled {
        guard let outcome = await self?.attempt(key, at: address), !Task.isCancelled else { return }
        let wait: Double
        switch outcome {
        case .done:
          return
        case let .again(seconds):
          failures = 0
          normal = seconds
          wait = seconds
        case .failed:
          failures += 1
          wait = failures >= Self.failuresBeforeSlowing ? Self.slowRetrySeconds : min(normal, Self.slowRetrySeconds)
        }
        do { try await time.sleep(for: wait) } catch { return }
      }
    }
  }

  private func attempt(_ key: Key, at address: URL) async -> Outcome {
    guard let file = try? await fetcher.fetch(address), !Task.isCancelled else { return .failed }
    switch key {
    case let .launch(id):
      guard let launch = try? LaunchFile.decode(file.data), launch.id == id else { return .failed }
      observe(file)
      launchFiles[id] = launch
      return .again(after: Double(launch.refreshSeconds))
    case let .moments(id):
      guard let moments = try? MomentsFile.decode(file.data), moments.videoID == id else { return .failed }
      observe(file)
      momentsFiles[id] = moments
      return .done
    }
  }

  private func observe(_ file: FetchedFile) {
    if let serverDate = file.serverDate { time.observe(serverDate: serverDate) }
  }
}
