@testable import AdAstraTV
import XCTest

final class PrivacyPolicyTests: XCTestCase {
  private let rocketMaker = "Space" + "X"

  func testThePolicyShipsInsideTheApp() {
    XCTAssertTrue(PrivacyPolicy.text.hasPrefix("PRIVACY POLICY"), "the text is missing from the app bundle")
    XCTAssertGreaterThan(PrivacyPolicy.text.count, 2000)
  }

  func testThePolicyNamesNoOneButTheMaker() {
    XCTAssertFalse(PrivacyPolicy.text.contains(rocketMaker))
  }

  func testTheStatementNamesTheRocketMakerOnceAndKeepsItsApostrophe() {
    XCTAssertEqual(SettingsText.statement.components(separatedBy: rocketMaker).count - 1, 1)
    XCTAssertTrue(SettingsText.statement.contains("isn\u{2019}t"))
    XCTAssertTrue(SettingsText.statement.hasSuffix("It has no ads, purchases, or tracking."))
  }

  func testTheMakersLineIsWordForWord() {
    XCTAssertEqual(SettingsText.maker, "Made by Brett Davies. Privacy and support: adastratv.davies.fyi")
  }
}
