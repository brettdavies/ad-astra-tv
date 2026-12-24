@testable import AdAstraCore
import XCTest

final class ShelfStyleTests: XCTestCase {
  private func makeDefaults() -> UserDefaults {
    let name = "ShelfStyleTests.\(UUID().uuidString)"
    addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: name) }
    return UserDefaults(suiteName: name)!
  }

  private func makeBundle(groupID: Any?) throws -> Bundle {
    let folder = FileManager.default.temporaryDirectory.appending(path: "bundle-\(UUID().uuidString).bundle")
    let contents = folder.appending(path: "Contents")
    try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
    var info: [String: Any] = ["CFBundleIdentifier": "test.bundle"]
    if let groupID { info[ShelfStyle.groupInfoKey] = groupID }
    try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
      .write(to: contents.appending(path: "Info.plist"))
    addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
    return try XCTUnwrap(Bundle(url: folder))
  }

  func testTheStoredWordsAndTheKeyAreTheContractBetweenTheAppAndTheExtension() {
    XCTAssertEqual(ShelfStyle.key, "shelfStyle")
    XCTAssertEqual(ShelfStyle.cards.rawValue, "cards")
    XCTAssertEqual(ShelfStyle.fullScreen.rawValue, "fullScreen")
  }

  func testNoStoreReadsAsCards() {
    XCTAssertEqual(ShelfStyle.read(from: nil), .cards)
  }

  func testAnEmptyStoreReadsAsCards() {
    XCTAssertEqual(ShelfStyle.read(from: makeDefaults()), .cards)
  }

  func testBothValuesAreRead() {
    for style in [ShelfStyle.cards, .fullScreen] {
      let defaults = makeDefaults()
      defaults.set(style.rawValue, forKey: ShelfStyle.key)
      XCTAssertEqual(ShelfStyle.read(from: defaults), style)
    }
  }

  func testAnUnknownWordOrAValueOfTheWrongKindReadsAsCards() {
    for wrong in ["Full Screen", "fullscreen", "full-screen", "carousel", "", " fullScreen", 2, true, ["fullScreen"]] as [Any] {
      let defaults = makeDefaults()
      defaults.set(wrong, forKey: ShelfStyle.key)
      XCTAssertEqual(ShelfStyle.read(from: defaults), .cards, "\(wrong)")
    }
  }

  func testAnotherKeyDoesNotChangeTheStyle() {
    let defaults = makeDefaults()
    defaults.set("fullScreen", forKey: "style")
    XCTAssertEqual(ShelfStyle.read(from: defaults), .cards)
  }

  func testABundleWithoutAGroupIDHasNoSharedStore() throws {
    XCTAssertNil(try ShelfStyle.sharedDefaults(in: makeBundle(groupID: nil)))
  }

  func testAnEmptyOrWrongKindOfGroupIDHasNoSharedStore() throws {
    for wrong in ["", 7, true, ["group.test"]] as [Any] {
      XCTAssertNil(try ShelfStyle.sharedDefaults(in: makeBundle(groupID: wrong)), "\(wrong)")
    }
  }

  func testTheGroupIDInTheBundleNamesTheSharedStore() throws {
    let name = "group.ShelfStyleTests.\(UUID().uuidString)"
    addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: name) }
    let shared = try XCTUnwrap(try ShelfStyle.sharedDefaults(in: makeBundle(groupID: name)))
    shared.set("fullScreen", forKey: ShelfStyle.key)
    XCTAssertEqual(ShelfStyle.read(from: UserDefaults(suiteName: name)), .fullScreen)
    XCTAssertNil(UserDefaults.standard.string(forKey: ShelfStyle.key), "the style went to the standard store")
  }
}
