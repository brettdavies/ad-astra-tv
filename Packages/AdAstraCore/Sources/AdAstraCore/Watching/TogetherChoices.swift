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

  public mutating func drop(missingFrom catalog: Catalog) {
    let present = Set(catalog.videos.map(\.id))
    ids.removeAll { !present.contains($0) }
  }
}
