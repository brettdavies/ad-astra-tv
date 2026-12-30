import Foundation
import Observation

@MainActor @Observable
public final class LaunchStore {
  public static let slowRetrySeconds: Double = 30
  public static let failuresBeforeSlowing = 3
  public static let firstRetrySeconds = Double(LaunchFile.refreshRange.lowerBound)

  private enum Attempt {
    case failed
    case again(after: Double)
  }

  private var launchFiles: [String: LaunchFile] = [:]
  @ObservationIgnored private var requests: [String: Int] = [:]
  @ObservationIgnored private var loops: [String: Task<Void, Never>] = [:]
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

  public func request(launch id: String, at url: URL) {
    requests[id, default: 0] += 1
    guard loops[id] == nil else { return }
    loops[id] = read(id, from: location.resolve(url))
  }

  /// Reads a requested file now instead of at its next refresh. The one already read stays until then.
  public func readAgain(launch id: String, at url: URL) {
    guard let loop = loops[id] else { return }
    loop.cancel()
    loops[id] = read(id, from: location.resolve(url))
  }

  public func release(launch id: String) {
    guard let count = requests[id] else { return }
    guard count == 1 else {
      requests[id] = count - 1
      return
    }
    requests[id] = nil
    loops.removeValue(forKey: id)?.cancel()
    launchFiles[id] = nil
  }

  private func read(_ id: String, from address: URL) -> Task<Void, Never> {
    let time = time
    return Task { [weak self] in
      var failures = 0
      var normal = Self.firstRetrySeconds
      while !Task.isCancelled {
        guard let outcome = await self?.attempt(id, at: address), !Task.isCancelled else { return }
        let wait: Double
        switch outcome {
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

  private func attempt(_ id: String, at address: URL) async -> Attempt {
    guard let file = try? await fetcher.fetch(address), !Task.isCancelled,
          let launch = try? LaunchFile.decode(file.data), launch.id == id
    else { return .failed }
    observe(file)
    launchFiles[id] = launch
    return .again(after: Double(launch.refreshSeconds))
  }

  private func observe(_ file: FetchedFile) {
    if let serverDate = file.serverDate { time.observe(serverDate: serverDate) }
  }
}
