import UIKit
import XCTest

final class HostTests: XCTestCase {
  func testHostRegistersTheBundledFont() {
    XCTAssertNotNil(UIFont(name: "D-DIN", size: 20))
  }
}
