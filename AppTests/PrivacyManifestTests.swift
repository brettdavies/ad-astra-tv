import XCTest

final class PrivacyManifestTests: XCTestCase {
  private let expected: NSDictionary = [
    "NSPrivacyTracking": false,
    "NSPrivacyTrackingDomains": [String](),
    "NSPrivacyAccessedAPITypes": [
      [
        "NSPrivacyAccessedAPIType": "NSPrivacyAccessedAPICategoryUserDefaults",
        "NSPrivacyAccessedAPITypeReasons": ["CA92.1"],
      ],
    ],
    "NSPrivacyCollectedDataTypes": [
      [
        "NSPrivacyCollectedDataType": "NSPrivacyCollectedDataTypeOtherDiagnosticData",
        "NSPrivacyCollectedDataTypeLinked": false,
        "NSPrivacyCollectedDataTypeTracking": false,
        "NSPrivacyCollectedDataTypePurposes": ["NSPrivacyCollectedDataTypePurposeAppFunctionality"],
      ],
    ],
  ]

  func testAppBundleCarriesTheManifestAtItsTop() throws {
    let url = try XCTUnwrap(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
    XCTAssertEqual(url.deletingLastPathComponent().standardizedFileURL, Bundle.main.bundleURL.standardizedFileURL)
  }

  func testManifestHoldsExactlyTheDeclaredKeysAndValues() throws {
    let url = try XCTUnwrap(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
    let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil)
    let manifest = try XCTUnwrap(plist as? NSDictionary)
    XCTAssertEqual(Set(manifest.allKeys.map { "\($0)" }), Set(expected.allKeys.map { "\($0)" }))
    XCTAssertEqual(manifest, expected)
  }
}
