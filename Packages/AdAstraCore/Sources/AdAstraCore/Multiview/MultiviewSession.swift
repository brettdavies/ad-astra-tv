import Foundation

public struct MultiviewSession: Sendable, Equatable {
  public private(set) var videos: [Video]
  public private(set) var hiddenLive: [Video]
  public private(set) var finished: Set<String> = []

  private let mode: MultiviewMode
  private var sound = SoundHistory()
  private var quality = QualityRules()

  public init(live: [Video], first: Video? = nil, soundOn: String? = nil, mode: MultiviewMode?) {
    self.mode = mode ?? .upToFour
    let capacity = self.mode == .two ? 2 : TileLayout.maxPictures
    let newest = live.sorted { $0.date != $1.date ? $0.date > $1.date : $0.id < $1.id }
    var shown: [Video]
    if let first {
      shown = [first] + newest.filter { $0.id != first.id }.prefix(capacity - 1)
    } else {
      shown = Array(newest.prefix(capacity))
      if let named = newest.first(where: { $0.id == soundOn }), !shown.contains(named), !shown.isEmpty {
        shown[shown.count - 1] = named
      }
    }
    videos = shown
    hiddenLive = newest.filter { live in !shown.contains { $0.id == live.id } }
    let heard = first?.id ?? soundOn.flatMap { id in shown.first { $0.id == id }?.id } ?? shown.first?.id
    if let heard { sound.hear(heard) }
  }

  public var soundID: String? { sound.current }
  public var moreLiveCount: Int { mode == .upToFour ? hiddenLive.count : 0 }
  public var frames: [TileFrame] { TileLayout.frames(forPictures: videos.count) }
  public var allFinished: Bool { !videos.isEmpty && videos.allSatisfy { finished.contains($0.id) } }
  public var maximumHeight: Int { quality.maximumHeight }

  public func index(of id: String) -> Int? { videos.firstIndex { $0.id == id } }

  @discardableResult
  public mutating func hear(_ id: String) -> Bool {
    guard index(of: id) != nil, sound.current != id else { return false }
    sound.hear(id)
    return true
  }

  @discardableResult
  public mutating func finish(_ id: String) -> String? {
    guard index(of: id) != nil else { return nil }
    let hadSound = sound.current == id
    finished.insert(id)
    sound.remove(id)
    guard hadSound else { return nil }
    while let current = sound.current, finished.contains(current) { sound.remove(current) }
    if sound.current == nil, let next = videos.first(where: { !finished.contains($0.id) }) {
      sound.hear(next.id)
    }
    return sound.current
  }

  @discardableResult
  public mutating func recordStall(at time: Date) -> Bool {
    quality.recordStall(at: time)
  }
}
