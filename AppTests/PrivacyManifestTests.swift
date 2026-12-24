import XCTest

final class PrivacyManifestTests: XCTestCase {
  private let expected: NSDictionary = [
    "NSPrivacyTracking": false,
    "NSPrivacyTrackingDomains": [String](),
    "NSPrivacyAccessedAPITypes": [
      [
        "NSPrivacyAccessedAPIType": "NSPrivacyAccessedAPICategoryUserDefaults",
        "NSPrivacyAccessedAPITypeReasons": ["CA92.1", "1C8F.1"],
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
    try assertManifest(of: Bundle.main)
  }

  func testTheExtensionCarriesTheSameManifestAtItsTop() throws {
    let plugIns = try XCTUnwrap(Bundle.main.builtInPlugInsURL)
    let bundle = try XCTUnwrap(Bundle(url: plugIns.appending(path: "TopShelf.appex")))
    let url = try XCTUnwrap(bundle.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
    XCTAssertEqual(url.deletingLastPathComponent().standardizedFileURL, bundle.bundleURL.standardizedFileURL)
    try assertManifest(of: bundle)
  }

  private func assertManifest(of bundle: Bundle) throws {
    let url = try XCTUnwrap(bundle.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
    let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil)
    let manifest = try XCTUnwrap(plist as? NSDictionary)
    XCTAssertEqual(Set(manifest.allKeys.map { "\($0)" }), Set(expected.allKeys.map { "\($0)" }))
    XCTAssertEqual(manifest, expected)
  }
}
