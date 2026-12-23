import Foundation

public enum PlacePolicy: Sendable, Equatable {
  case save
  case never
  case after(seconds: Double)
}

@MainActor
public final class PlaceKeeper {
  public static let saveInterval: Double = 10
  public static let edgeSeconds: Double = 5

  public private(set) var policy: PlacePolicy = .save
  public var isHeld = false

  private let places: SavedPlaces
  private let videoID: String
  private var watched: Double = 0
  private var sinceSave: Double = 0
  private var hasSaved = false

  public init(places: SavedPlaces, videoID: String) {
    self.places = places
    self.videoID = videoID
  }

  public func setPolicy(_ policy: PlacePolicy) {
    self.policy = policy
    watched = 0
    sinceSave = 0
    hasSaved = false
  }

  public func tick(elapsed: Double, position: Double, duration: Double?) {
    guard !isHeld else { return }
    watched += elapsed
    guard mayChangePlace else { return }
    sinceSave += elapsed
    guard !hasSaved || sinceSave >= Self.saveInterval else { return }
    hasSaved = true
    sinceSave = 0
    record(position: position, duration: duration)
  }

  public func saveNow(position: Double, duration: Double?) {
    guard !isHeld, mayChangePlace else { return }
    record(position: position, duration: duration)
  }

  private var mayChangePlace: Bool {
    switch policy {
    case .save: watched >= Self.saveInterval
    case .never: false
    case let .after(seconds): watched >= seconds
    }
  }

  private func record(position: Double, duration: Double?) {
    guard let duration, duration > 0 else { return }
    if position <= Self.edgeSeconds || duration - position <= Self.edgeSeconds {
      places.clear(videoID)
    } else {
      places.save(position, for: videoID)
    }
  }
}
