import AdAstraTestSupport
import XCTest

@testable import AdAstraCore

final class Locked<Value: Sendable>: @unchecked Sendable {
  private let lock = NSLock()
  private var stored: Value

  init(_ value: Value) { stored = value }

  var value: Value { lock.withLock { stored } }

  func set(_ value: Value) { lock.withLock { stored = value } }
}

extension Locked where Value == [String] {
  func append(_ item: String) { lock.withLock { stored.append(item) } }
}
