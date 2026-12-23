import Foundation

/// Where each recorded video was left, in seconds, kept on this device only.
@MainActor
public final class SavedPlaces {
  static let storageKey = "savedPlaces"

  private let defaults: UserDefaults

  public init(defaults: UserDefaults) {
    self.defaults = defaults
  }

  public func place(for videoID: String) -> Double? {
    guard let seconds = stored()[videoID], Self.isValid(seconds) else { return nil }
    return seconds
  }

  public func save(_ seconds: Double, for videoID: String) {
    guard Self.isValid(seconds) else { return }
    var places = stored()
    places[videoID] = seconds
    defaults.set(places, forKey: Self.storageKey)
  }

  public func clear(_ videoID: String) {
    var places = stored()
    guard places.removeValue(forKey: videoID) != nil else { return }
    defaults.set(places, forKey: Self.storageKey)
  }

  private func stored() -> [String: Double] {
    (defaults.dictionary(forKey: Self.storageKey) ?? [:]).compactMapValues { $0 as? Double }
  }

  private static func isValid(_ seconds: Double) -> Bool {
    seconds.isFinite && seconds >= 0
  }
}
