import Foundation
import Observation

public enum MultiviewMode: String, Sendable, Equatable {
  case two
  case upToFour
}

@MainActor @Observable
public final class Preferences {
  static let showsBroadcastsKey = "showsBroadcasts"
  static let showsVideosKey = "showsVideos"
  static let multiviewModeKey = "multiviewMode"
  static let multiviewControlsShownKey = "multiviewControlsShown"
  static let videoDescriptionsKey = "videoDescriptions"
  static let spaceflightTermsKey = "spaceflightTerms"

  public var filters: VideoFilters {
    didSet {
      defaults.set(filters.showsBroadcasts, forKey: Self.showsBroadcastsKey)
      defaults.set(filters.showsVideos, forKey: Self.showsVideosKey)
    }
  }

  public var multiviewMode: MultiviewMode? {
    didSet { defaults.set(multiviewMode?.rawValue, forKey: Self.multiviewModeKey) }
  }

  public var multiviewControlsShown: Bool {
    didSet { defaults.set(multiviewControlsShown, forKey: Self.multiviewControlsShownKey) }
  }

  public var videoDescriptions: Bool {
    didSet { defaults.set(videoDescriptions, forKey: Self.videoDescriptionsKey) }
  }

  public var spaceflightTerms: Bool {
    didSet { defaults.set(spaceflightTerms, forKey: Self.spaceflightTermsKey) }
  }

  public var shelfStyle: ShelfStyle {
    didSet { shared.set(shelfStyle.rawValue, forKey: ShelfStyle.key) }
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
    multiviewMode = defaults.string(forKey: Self.multiviewModeKey).flatMap(MultiviewMode.init(rawValue:))
    multiviewControlsShown = Self.bool(defaults, Self.multiviewControlsShownKey, fallback: false)
    videoDescriptions = Self.bool(defaults, Self.videoDescriptionsKey, fallback: false)
    spaceflightTerms = Self.bool(defaults, Self.spaceflightTermsKey, fallback: false)
  }

  private static func bool(_ defaults: UserDefaults, _ key: String, fallback: Bool) -> Bool {
    defaults.object(forKey: key) as? Bool ?? fallback
  }
}
