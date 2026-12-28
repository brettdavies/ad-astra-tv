import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import SwiftUI
import XCTest

@MainActor
final class CountdownRoomTests: CountdownTestCase {
  private static let lineHeight = 42
  private static let safeRows = 60 ..< 1020
  private static let long = Array(repeating: "carries many satellites", count: 20).joined(separator: " ")
  private static let twoLines = "A long name that takes up two lines on the page"

  private struct Drawn {
    /// Each line of words, from the launch's name to the credit.
    let lines: [Range<Int>]
    let contentHeight: CGFloat
  }

  /// The page with a description, or with no livestream listed if there is none, and with every other part at its longest if `isFull`.
  private func draw(description: String?, isFull: Bool = false, size: DynamicTypeSize = .large) async throws -> Drawn {
    // Here the moved launch time has a date in both parts, and so takes two lines.
    let zone = NSTimeZone.default
    NSTimeZone.default = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
    defer { NSTimeZone.default = zone }
    let credit = isFull ? Self.twoLines + " with a photographer and a licence" : "Short"
    let bed = try await open([("a", 86000)])
    let list = "\(Feed.root)/v1/photos.json"
    let photo = try ["id": "p", "url": saved(.black), "credit": credit, "pictured": isFull ? Self.twoLines : "Short", "takenMonth": "2024-09"]
    let photos = try JSONSerialization.data(withJSONObject: ["schemaVersion": 1, "photos": [photo]] as [String: Any])
    try bed.fixture.fetcher.reply(.file(photos), for: XCTUnwrap(URL(string: list)))
    let own = description.map { Feed.broadcast("show", of: "a", state: "upcoming").merging(["description": $0]) { $1 } }
    let planned = bed.fixture.clock.addingTimeInterval(isFull ? 40000 : 86000)
    let launch = Feed.plannedLaunch("a", at: planned)
      .merging(["title": isFull ? Self.twoLines : "Name", "photos": ["p"]]) { $1 }
    bed.fixture.publish([own].compactMap(\.self), launches: [launch], photos: list)
    bed.fixture.serveFile("a", "scheduled", planned: planned)
    await bed.fixture.refreshCatalog()
    await bed.fixture.pass(60)
    XCTAssertEqual(bed.countdown.plainLine, description)
    XCTAssertEqual(bed.countdown.credits.map(\.line), [credit])
    XCTAssertEqual(bed.countdown.words.detail?.contains("moved from"), isFull)

    let window = try show(CountdownScreen(model: bed.fixture.model, launchID: "a").dynamicTypeSize(size))
    try await waitForTheFade()
    defer { window.isHidden = true }
    let ink = try IndexSet(inkRows(in: window)).rangeView.map(\.self)
    return try Drawn(lines: ink, contentHeight: XCTUnwrap(scrollView(in: window)).contentSize.height)
  }

  private func scrollView(in view: UIView) -> UIScrollView? {
    view as? UIScrollView ?? view.subviews.lazy.compactMap(scrollView).first
  }

  private func inkRows(in window: UIWindow) throws -> [Int] {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let image = try XCTUnwrap(UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
      window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
    }.cgImage)
    let (width, height) = (image.width, image.height)
    var pixels = [UInt8](repeating: 0, count: width * height)
    let context = try XCTUnwrap(CGContext(
      data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
    ))
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    return (0 ..< height).filter { row in pixels[row * width ..< (row + 1) * width].contains { $0 > 90 } }
  }

  func testTheDescriptionTakesFiveLinesWhenThereIsRoom() async throws {
    let one = try await draw(description: "One line.").lines
    let five = try await draw(description: Self.long).lines
    XCTAssertEqual(try XCTUnwrap(one.first).lowerBound - XCTUnwrap(five.first).lowerBound, 4 * Self.lineHeight, accuracy: 3)
    XCTAssertEqual(five.last, one.last, "the credit moved")
  }

  func testTheDescriptionAloneGivesUpLinesToKeepThePageInsideTheSafeArea() async throws {
    let one = try await draw(description: "One line.", isFull: true).lines
    let full = try await draw(description: Self.long, isFull: true).lines
    XCTAssertTrue(try Self.safeRows.contains(XCTUnwrap(full.first).lowerBound), "the page starts at \(full[0])")
    XCTAssertEqual(full.prefix(2).map(\.count), one.prefix(2).map(\.count), "the name lost a line")
    XCTAssertEqual(one.count, 13, "a line is missing beside a short description")
    XCTAssertGreaterThan(full.count, one.count, "the description fell to one line")
    XCTAssertEqual(full.suffix(10), one.suffix(10), "a line under the description was cut or moved")
  }

  func testAtTheLargestTextTheClockShrinksUntilThePageFits() async throws {
    let page = try await draw(description: Self.long, isFull: true, size: .accessibility5)
    XCTAssertEqual(page.contentHeight, CGFloat(Self.safeRows.count))
    XCTAssertTrue(try Self.safeRows.contains(XCTUnwrap(page.lines.first).lowerBound), "the page starts at \(page.lines[0])")
    XCTAssertEqual(page.lines.count, 12, "a line is missing")
  }

  func testWhereTheClockStopsAtTheNamesSizeTheScrollViewKnowsThatThePageIsTaller() async throws {
    let page = try await draw(description: nil, isFull: true, size: .accessibility5)
    XCTAssertGreaterThan(page.contentHeight, CGFloat(Self.safeRows.count))
  }
}
