import Foundation

/// The video IDs chosen for Launch Together, in the order chosen: the first is the first picture.
public struct TogetherChoices: Sendable, Equatable {
  public enum Answer: Sendable, Equatable {
    case chosen, removed, full
  }

  public static let minimum = 2
  public static let limit = 4

  public private(set) var ids: [String] = []

  public init(_ ids: [String] = []) {
    for id in ids where !self.ids.contains(id) && self.ids.count < Self.limit {
      self.ids.append(id)
    }
  }

  public var first: String? { ids.first }

  /// Chooses an ID, or takes it out when it is already chosen. A fifth changes nothing and answers `.full`.
  @discardableResult
  public mutating func press(_ id: String) -> Answer {
    if let index = ids.firstIndex(of: id) {
      ids.remove(at: index)
      return .removed
    }
    guard ids.count < Self.limit else { return .full }
    ids.append(id)
    return .chosen
  }

  /// Keeps an ID only while its video is in the Catalog, passes `TogetherPair.canStart`, and in a landing mode has a
  /// landing of the kind in its entry.
  public mutating func drop(missingFrom catalog: Catalog, mode: TogetherMode = .launch) {
    let lookup = LaunchNarrowing.Lookup(catalog.launches)
    let startable = Set(
      catalog.videos.filter { video in
        let launch = lookup.launch(of: video)
        return TogetherPair.canStart(video, launch: launch) && launch.map(mode.offers) == true
      }.map(\.id)
    )
    ids.removeAll { !startable.contains($0) }
  }

  /// Takes out the launches whose entry names no landing of `kind`, and says how many it took out.
  @discardableResult
  public mutating func drop(notOffering kind: LandingKind, in catalog: Catalog) -> Int {
    let lookup = LaunchNarrowing.Lookup(catalog.launches)
    let byID = Dictionary(catalog.videos.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    let before = ids.count
    ids.removeAll { id in
      guard let launch = byID[id].flatMap(lookup.launch(of:)) else { return false }
      return !LandingRules.offers(launch, kind: kind)
    }
    return before - ids.count
  }
}
