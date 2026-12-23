import Foundation

public struct MultiviewSession: Sendable, Equatable {
  public internal(set) var videos: [Video]
  public internal(set) var liveVideos: [Video]
  public internal(set) var finished: Set<String> = []
  public internal(set) var aside: [String] = []
  public internal(set) var mode: MultiviewMode

  var sound = SoundHistory()
  private var quality = QualityRules()

  public init(live: [Video], first: Video? = nil, soundOn: String? = nil, mode: MultiviewMode?) {
    let remembered = mode ?? .upToFour
    self.mode = remembered
    let capacity = remembered == .two ? 2 : TileLayout.maxPictures
    let newest = Self.newestFirst(live)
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
    liveVideos = newest
    let heard = first?.id ?? soundOn.flatMap { id in shown.first { $0.id == id }?.id } ?? shown.first?.id
    if let heard { sound.hear(heard) }
  }

  public var soundID: String? { sound.current }
  public var hiddenLive: [Video] { liveVideos.filter { live in !videos.contains { $0.id == live.id } } }
  public var shownMode: MultiviewMode? { ControlRules.selectedMode(ofPictures: videos.count) }
  public var moreLiveCount: Int { shownMode == .upToFour ? hiddenLive.count : 0 }
  public var soundIsOver: Bool { soundID.map(finished.contains) ?? false }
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
