import Foundation

public struct ShelfLoader: Sendable {
  public static let limitSeconds: Double = 3

  private let location: CatalogLocation
  private let isDebug: Bool
  private let fetcher: any Fetcher
  private let time: any TimeSource
  private let calendar: Calendar

  public init(
    location: CatalogLocation, isDebug: Bool, fetcher: any Fetcher, time: any TimeSource, calendar: Calendar
  ) {
    self.location = location
    self.isDebug = isDebug
    self.fetcher = fetcher
    self.time = time
    self.calendar = calendar
  }

  /// Nothing comes back when the manifest is late, broken, or empty.
  public func load() async -> [ShelfItem] {
    guard let file = await fetchManifest(),
          let catalog = try? CatalogDecoder(hosts: location.streamHosts(isDebug: isDebug)).decode(file.data)
    else { return [] }
    let clock = CorrectedTime(base: time)
    if let serverDate = file.serverDate { clock.observe(serverDate: serverDate) }
    return ShelfPlan.items(in: catalog, now: clock.now, calendar: calendar, clockOffset: clock.offsetSeconds)
  }

  private func fetchManifest() async -> FetchedFile? {
    let fetcher = fetcher
    let time = time
    let url = location.resolve(location.manifestURL)
    return await withTaskGroup(of: FetchedFile?.self) { group in
      group.addTask { try? await fetcher.fetch(url) }
      group.addTask {
        try? await time.sleep(for: Self.limitSeconds)
        return nil
      }
      let first = await group.next() ?? nil
      group.cancelAll()
      return first
    }
  }
}
