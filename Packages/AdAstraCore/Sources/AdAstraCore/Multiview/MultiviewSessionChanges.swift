import Foundation

public enum SessionAddition: Sendable, Equatable {
  case filled, replaced(String), none
}

public extension MultiviewSession {
  @discardableResult
  mutating func add(_ video: Video) -> SessionAddition {
    guard index(of: video.id) == nil else { return .none }
    aside.removeAll { $0 == video.id }
    let target = soundID ?? videos.first?.id
    guard videos.count >= TileLayout.maxPictures || soundIsOver, let target, let at = index(of: target) else {
      videos.append(video)
      return .filled
    }
    forget(target)
    videos[at] = video
    sound.hear(video.id)
    return .replaced(target)
  }

  mutating func remove(_ id: String) {
    guard let at = index(of: id) else { return }
    videos.remove(at: at)
    forget(id)
    if soundID == nil { settleSound() }
  }

  @discardableResult
  mutating func keepTwo() -> [String] {
    mode = .two
    guard videos.count > 2, let current = soundID, index(of: current) != nil else { return [] }
    let before = sound.previous.flatMap { index(of: $0) == nil ? nil : $0 }
    let others = videos.filter { $0.id != current }
    let kept = before ?? others.first { !finished.contains($0.id) }?.id ?? others.first?.id
    let removed = videos.filter { $0.id != current && $0.id != kept }.map(\.id)
    videos.removeAll { removed.contains($0.id) }
    for id in removed { forget(id) }
    aside = removed
    return removed
  }

  @discardableResult
  mutating func widen(using candidates: [Video]) -> [Video] {
    mode = .upToFour
    let room = TileLayout.maxPictures - videos.count
    let current = Dictionary(candidates.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    let wanted = aside.compactMap { current[$0] } + candidates.filter(\.isLive)
    var added: [Video] = []
    for video in wanted where added.count < room {
      guard index(of: video.id) == nil, !added.contains(where: { $0.id == video.id }) else { continue }
      added.append(video)
    }
    videos.append(contentsOf: added)
    aside = aside.filter { id in current[id] != nil && index(of: id) == nil }
    return added
  }

  mutating func makeLarge(_ id: String) {
    guard let at = index(of: id), at > 0 else { return }
    videos.insert(videos.remove(at: at), at: 0)
  }

  mutating func reopen(_ id: String) {
    finished.remove(id)
  }

  mutating func replace(_ id: String, with video: Video) {
    guard let at = index(of: id) else { return }
    videos[at] = video
    finished.remove(id)
  }

  mutating func update(live: [Video]) {
    liveVideos = Self.newestFirst(live)
  }
}

extension MultiviewSession {
  static func newestFirst(_ videos: [Video]) -> [Video] {
    videos.sorted { $0.date != $1.date ? $0.date > $1.date : $0.id < $1.id }
  }

  mutating func forget(_ id: String) {
    finished.remove(id)
    sound.remove(id)
  }

  mutating func settleSound() {
    guard let next = videos.first(where: { !finished.contains($0.id) }) ?? videos.first else { return }
    sound.hear(next.id)
  }
}
