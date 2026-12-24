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

  @ObservationIgnored private let defaults: UserDefaults

  public init(defaults: UserDefaults) {
    self.defaults = defaults
    filters = VideoFilters(
      showsBroadcasts: Self.bool(defaults, Self.showsBroadcastsKey, fallback: true),
      showsVideos: Self.bool(defaults, Self.showsVideosKey, fallback: true)
    )
    multiviewMode = defaults.string(forKey: Self.multiviewModeKey).flatMap(MultiviewMode.init(rawValue:))
    multiviewControlsShown = Self.bool(defaults, Self.multiviewControlsShownKey, fallback: false)
    videoDescriptions = Self.bool(defaults, Self.videoDescriptionsKey, fallback: false)
    spaceflightTerms = Self.bool(defaults, Self.spaceflightTermsKey, fallback: false)
  }

  private static func bool(_ defaults: UserDefaults, _ key: String, fallback: Bool) -> Bool {
    defaults.object(forKey: key) as? Bool ?? fallback
  }
}
