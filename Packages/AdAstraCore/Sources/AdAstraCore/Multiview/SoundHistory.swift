import Foundation

public struct SoundHistory: Sendable, Equatable {
  private var heard: [String] = []

  public init() {}

  public var current: String? { heard.last }

  public mutating func hear(_ id: String) {
    heard.removeAll { $0 == id }
    heard.append(id)
  }

  public mutating func remove(_ id: String) {
    heard.removeAll { $0 == id }
  }
}
