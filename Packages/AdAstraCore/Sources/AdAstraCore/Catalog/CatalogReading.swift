import Foundation

enum CatalogSource: Sendable {
  case file(URL)
  case data(Data)
}

enum CatalogReading {
  static func fetch(_ url: URL, using fetcher: any Fetcher, time: CorrectedTime) async -> FetchedFile? {
    await withTaskGroup(of: FetchedFile?.self) { group in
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

  @concurrent
  static func read<Value: Sendable>(
    _ source: CatalogSource, using reading: @Sendable (Data) throws -> Value
  ) async -> Value? {
    switch source {
    case let .file(url): (try? Data(contentsOf: url)).flatMap { try? reading($0) }
    case let .data(data): try? reading(data)
    }
  }
}
