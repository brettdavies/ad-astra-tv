import AdAstraCore
@testable import AdAstraTV
import XCTest

@MainActor
final class AppGroupTests: XCTestCase {
  private func groupID(of bundle: Bundle) -> String? {
    bundle.object(forInfoDictionaryKey: "APP_GROUP_ID") as? String
  }

  private func theExtension() throws -> Bundle {
    let plugIns = try XCTUnwrap(Bundle.main.builtInPlugInsURL, "the app has no plug-ins folder")
    return try XCTUnwrap(Bundle(url: plugIns.appending(path: "TopShelf.appex")))
  }

  func testTheAppAndTheExtensionCarryTheSameGroupNamedAfterTheApp() throws {
    let app = try XCTUnwrap(groupID(of: .main), "the app has no APP_GROUP_ID")
    let shelf = try XCTUnwrap(groupID(of: theExtension()), "the extension has no APP_GROUP_ID")
    XCTAssertEqual(app, shelf)
    XCTAssertEqual(app, try "group.\(XCTUnwrap(Bundle.main.bundleIdentifier))")
  }

  func testTheAppCanOpenTheGroupsFolder() throws {
    let group = try XCTUnwrap(groupID(of: .main))
    XCTAssertNotNil(
      FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group),
      "the app is not a member of \(group): its entitlements lack the group"
    )
  }

  func testTheAppKeepsTheShelfStyleInTheGroupsStoreAndNotInItsOwn() throws {
    let shared = try XCTUnwrap(ShelfStyle.sharedDefaults(), "the app has no group store")
    let before = shared.object(forKey: ShelfStyle.key)
    addTeardownBlock { shared.set(before, forKey: ShelfStyle.key) }
    UserDefaults.standard.removeObject(forKey: ShelfStyle.key)

    let services = try AppServices.live()
    services.preferences.shelfStyle = .fullScreen

    XCTAssertEqual(shared.string(forKey: ShelfStyle.key), "fullScreen")
    XCTAssertNil(UserDefaults.standard.object(forKey: ShelfStyle.key), "the style went to the app's own store")
  }
}
