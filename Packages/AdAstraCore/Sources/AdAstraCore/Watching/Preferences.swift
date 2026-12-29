import Foundation
import Observation

@MainActor @Observable
public final class Preferences {
  static let spaceflightTermsKey = "spaceflightTerms"
  static let partsHintsKey = "partsHints"
  static let momentsLabelsKey = "momentsLabels"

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

  /// How many times the label that names the way into Moments has been shown.
  public var momentsLabels: Int {
    didSet { defaults.set(momentsLabels, forKey: Self.momentsLabelsKey) }
  }

  @ObservationIgnored private let defaults: UserDefaults
  @ObservationIgnored private let shared: UserDefaults

  /// `shared` holds only the shelf style, the one setting another process reads; nil keeps it in `defaults`.
  public init(defaults: UserDefaults, shared: UserDefaults? = nil) {
    self.defaults = defaults
    let sharedStore = shared ?? defaults
    self.shared = sharedStore
    shelfStyle = ShelfStyle.read(from: sharedStore)
    spaceflightTerms = Self.bool(defaults, Self.spaceflightTermsKey, fallback: false)
    partsHints = defaults.integer(forKey: Self.partsHintsKey)
    momentsLabels = defaults.integer(forKey: Self.momentsLabelsKey)
  }

  private static func bool(_ defaults: UserDefaults, _ key: String, fallback: Bool) -> Bool {
    defaults.object(forKey: key) as? Bool ?? fallback
  }
}
