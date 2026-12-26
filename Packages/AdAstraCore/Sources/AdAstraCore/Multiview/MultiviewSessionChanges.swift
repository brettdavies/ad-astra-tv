import Foundation

public enum SessionAddition: Sendable, Equatable {
  case filled, replaced(String), none
}

public extension MultiviewSession {
  @discardableResult
  mutating func add(_ video: Video) -> SessionAddition {
    guard index(of: video.id) == nil else { return .none }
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
