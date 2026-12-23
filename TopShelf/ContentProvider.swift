import TVServices

final class ContentProvider: TVTopShelfContentProvider {
  override func loadTopShelfContent(completionHandler: @escaping ((any TVTopShelfContent)?) -> Void) {
    nonisolated(unsafe) let done = completionHandler
    Task { done(nil) }
  }
}
