import XCTest

final class BuildNumberTests: XCTestCase {
  private let numberLayer = Data("App Icon/Number/Content".utf8)

  private func version(ofBundleAt url: URL) throws -> String {
    let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: url.appendingPathComponent("Info.plist")), format: nil)
    return try XCTUnwrap((plist as? [String: Any])?["CFBundleVersion"] as? String)
  }

  private func carries(numberLayerIn bundle: Bundle) throws -> Bool {
    let car = try XCTUnwrap(bundle.url(forResource: "Assets", withExtension: "car"))
    return try Data(contentsOf: car).range(of: numberLayer) != nil
  }

  func testAppVersionIsADigitCount() throws {
    let version = try version(ofBundleAt: Bundle.main.bundleURL)
    XCTAssertNotNil(Int(version), "CFBundleVersion \(version) is not a plain count")
  }

  func testExtensionVersionMatchesTheApp() throws {
    let plugIns = try XCTUnwrap(Bundle.main.builtInPlugInsURL)
    let appVersion = try version(ofBundleAt: Bundle.main.bundleURL)
    let extensionVersion = try version(ofBundleAt: plugIns.appendingPathComponent("TopShelf.appex"))
    XCTAssertEqual(extensionVersion, appVersion)
  }

  #if DEBUG
  func testDebugBuildCountsTheCommits() throws {
    let version = try XCTUnwrap(Int(version(ofBundleAt: Bundle.main.bundleURL)))
    XCTAssertGreaterThan(version, 1, "Debug sets CFBundleVersion to the commit count; with no git history it keeps the xcconfig's 1")
  }

  func testDebugIconCarriesTheNumberLayer() throws {
    XCTAssertTrue(try carries(numberLayerIn: .main))
  }
  #else
  func testReleaseKeepsThePlainIcon() throws {
    XCTAssertFalse(try carries(numberLayerIn: .main))
  }
  #endif
}
