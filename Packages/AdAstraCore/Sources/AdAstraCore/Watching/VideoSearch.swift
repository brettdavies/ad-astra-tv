import Foundation

public struct VideoSearch: Sendable {
  private struct Entry: Sendable {
    let video: Video
    let title: SearchWords
    let description: SearchWords
  }

  private let entries: [Entry]

  public init(videos: [Video]) {
    entries = videos.map { Entry(video: $0, title: SearchWords($0.title), description: SearchWords($0.description)) }
  }

  /// Videos whose title or description holds every typed chunk, broadcasts before posted videos. Within each kind: whole
  /// words in the title first, then the title, then the rest, each group in the order the videos were given. `nil` when
  /// the text holds no letter or number.
  public func results(for text: String) -> [Video]? {
    let chunks = SearchWords.chunks(of: text)
    guard !chunks.isEmpty else { return nil }
    var wholeInTitle: [Video] = []
    var inTitle: [Video] = []
    var elsewhere: [Video] = []
    for entry in entries {
      let found = chunks.allSatisfy { entry.title.holds($0, whole: false) || entry.description.holds($0, whole: false) }
      guard found else { continue }
      if chunks.allSatisfy({ entry.title.holds($0, whole: true) }) {
        wholeInTitle.append(entry.video)
      } else if chunks.allSatisfy({ entry.title.holds($0, whole: false) }) {
        inTitle.append(entry.video)
      } else {
        elsewhere.append(entry.video)
      }
    }
    let found = wholeInTitle + inTitle + elsewhere
    return found.filter { $0.kind == .broadcast } + found.filter { $0.kind != .broadcast }
  }
}
