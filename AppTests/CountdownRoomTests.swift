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

  /// The screen's rows from the top of the launch's name to the bottom of the credit.
  private func rows(description: String, title: String = "Name", naming: String = "Short") async throws -> Range<Int> {
    let bed = try await open([("a", 86000)])
    let list = "\(Feed.root)/v1/photos.json"
    let photo = try ["id": "p", "url": saved(.black), "credit": naming, "pictured": naming, "takenMonth": "2024-09"]
    let photos = try JSONSerialization.data(withJSONObject: ["schemaVersion": 1, "photos": [photo]] as [String: Any])
    try bed.fixture.fetcher.reply(.file(photos), for: XCTUnwrap(URL(string: list)))
    let own = Feed.broadcast("show", of: "a", state: "upcoming").merging(["description": description]) { $1 }
    let launch = Feed.plannedLaunch("a", at: Feed.now.addingTimeInterval(86000))
      .merging(["title": title, "photos": ["p"]]) { $1 }
    bed.fixture.publish([own], launches: [launch], photos: list)
    await bed.fixture.refreshCatalog()
    XCTAssertEqual(bed.countdown.plainLine, description)
    XCTAssertEqual(bed.countdown.credits.map(\.line), [naming])

    let window = try show(CountdownScreen(model: bed.fixture.model, launchID: "a"))
    try await waitForTheFade()
    let ink = try inkRows(in: window)
    window.isHidden = true
    return try XCTUnwrap(ink.first) ..< XCTUnwrap(ink.last) + 1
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
    let one = try await rows(description: "One line.")
    let five = try await rows(description: Self.long)
    XCTAssertEqual(one.lowerBound - five.lowerBound, 4 * Self.lineHeight, accuracy: 3)
    XCTAssertEqual(five.upperBound, one.upperBound, "the credit moved")
  }

  func testTheDescriptionGivesUpLinesToKeepThePageInsideTheSafeArea() async throws {
    let words = "A long name that takes up two lines on the page of its launch"
    let full = try await rows(description: Self.long, title: words, naming: words + " with a photographer and a licence")
    XCTAssertTrue(Self.safeRows.contains(full.lowerBound), "the name starts at \(full.lowerBound)")
    XCTAssertLessThanOrEqual(full.upperBound, Self.safeRows.upperBound)
  }
}
