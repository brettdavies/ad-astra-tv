import AdAstraCore
import XCTest

final class CoreInfoTests: XCTestCase {
  func testModuleName() {
    XCTAssertEqual(CoreInfo.moduleName, "AdAstraCore")
  }
}
