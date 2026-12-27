import Foundation
import Observation

@MainActor @Observable
public final class Preferences {
  static let showsBroadcastsKey = "showsBroadcasts"
  static let showsVideosKey = "showsVideos"
  static let spaceflightTermsKey = "spaceflightTerms"
  static let partsHintsKey = "partsHints"

  public var filters: VideoFilters {
    didSet {
      defaults.set(filters.showsBroadcasts, forKey: Self.showsBroadcastsKey)
      defaults.set(filters.showsVideos, forKey: Self.showsVideosKey)
    }
  }

  public var spaceflightTerms: Bool {
    didSet { defaults.set(spaceflightTerms, forKey: Self.spaceflightTermsKey) }
  }

  public var shelfStyle: ShelfStyle {
    didSet { shared.set(shelfStyle.rawValue, forKey: ShelfStyle.key) }
  }

  /// How many times the hint about changing parts has been shown.
  public var partsHints: Int {
    didSet { defaults.set(partsHints, forKey: Self.partsHintsKey) }
  }

  @ObservationIgnored private let defaults: UserDefaults
  @ObservationIgnored private let shared: UserDefaults

  /// `shared` holds only the shelf style, the one setting another process reads; nil keeps it in `defaults`.
  public init(defaults: UserDefaults, shared: UserDefaults? = nil) {
    self.defaults = defaults
    let sharedStore = shared ?? defaults
    self.shared = sharedStore
    shelfStyle = ShelfStyle.read(from: sharedStore)
    filters = VideoFilters(
      showsBroadcasts: Self.bool(defaults, Self.showsBroadcastsKey, fallback: VideoFilters.firstChoice.showsBroadcasts),
      showsVideos: Self.bool(defaults, Self.showsVideosKey, fallback: VideoFilters.firstChoice.showsVideos)
    ).normalized
    spaceflightTerms = Self.bool(defaults, Self.spaceflightTermsKey, fallback: false)
    partsHints = defaults.integer(forKey: Self.partsHintsKey)
  }

  private static func bool(_ defaults: UserDefaults, _ key: String, fallback: Bool) -> Bool {
    defaults.object(forKey: key) as? Bool ?? fallback
  }
}
