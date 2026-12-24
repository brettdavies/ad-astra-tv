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
}
