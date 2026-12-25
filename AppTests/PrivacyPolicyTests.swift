@testable import AdAstraTV
import XCTest

final class PrivacyPolicyTests: XCTestCase {
  private let rocketMaker = "Space" + "X"

  func testThePolicyShipsInsideTheApp() {
    XCTAssertGreaterThan(PrivacyPolicy.text.count, 2000, "the text is missing from the app bundle")
  }

  func testThePolicyNamesNoOneButTheMaker() {
    XCTAssertFalse(PrivacyPolicy.text.contains(rocketMaker))
  }

  func testTheStatementNamesTheRocketMakerOnceAndKeepsItsApostrophe() {
    XCTAssertEqual(SettingsText.statement.components(separatedBy: rocketMaker).count - 1, 1)
    XCTAssertTrue(SettingsText.statement.contains("isn\u{2019}t"))
  }
}
