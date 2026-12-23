public enum EventKind: String, Sendable, Equatable, Hashable, Codable {
  case stageSeparation = "stage-separation"
  case landCatch = "land-catch"
  case deploy
  case other

  public init(from decoder: any Decoder) throws {
    let raw = try decoder.singleValueContainer().decode(String.self)
    self = EventKind(rawValue: raw) ?? .other
  }
}
