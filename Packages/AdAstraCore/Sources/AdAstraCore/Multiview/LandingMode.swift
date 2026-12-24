import Foundation

/// A landing event a picture can be lined up on; a launch's `landings` and its events name them by their title.
public enum LandingKind: String, Sendable, Equatable, Hashable, CaseIterable {
  case booster, ship

  var titlePrefix: String {
    switch self {
    case .booster: "Booster"
    case .ship: "Ship"
    }
  }

  public func owns(_ title: String) -> Bool {
    title.hasPrefix(titlePrefix)
  }
}

/// The event whose time is every picture's zero in Together.
public enum TogetherMode: Sendable, Equatable, Hashable {
  case launch
  case land(LandingKind)

  public var landingKind: LandingKind? {
    if case let .land(kind) = self { kind } else { nil }
  }

  /// Whether a launch's Catalog entry names what the mode lines up on; Launch Together lines up on every liftoff.
  public func offers(_ launch: LaunchEntry) -> Bool {
    landingKind.map { LandingRules.offers(launch, kind: $0) } ?? true
  }
}
