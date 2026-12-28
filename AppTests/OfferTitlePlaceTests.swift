@testable import AdAstraTV
import SwiftUI
import XCTest

@MainActor
final class OfferTitlePlaceTests: XCTestCase {
  func testTheTitleStandsInOnePlaceWhileTheBarStillTakesRoomAtTheBottom() async throws {
    let title = OfferTitleState()
    title.title = "Flight 1"
    title.isVisible = true
    let host = UIHostingController(rootView: OfferTitle(state: title))
    let window = try UIWindow(windowScene: XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene))
    window.rootViewController = host
    host.view.backgroundColor = .black
    window.isHidden = false
    try await Task.sleep(for: .milliseconds(500))
    let alone = try wordRows(in: window)
    XCTAssertGreaterThan(alone.count, 10, "no words were drawn")
    host.additionalSafeAreaInsets.bottom = 360
    try await Task.sleep(for: .milliseconds(500))
    XCTAssertEqual(try wordRows(in: window), alone, "the title moved with the bar")
  }

  private func wordRows(in window: UIWindow) throws -> ClosedRange<Int> {
    let (width, height) = (Int(window.bounds.width), Int(window.bounds.height))
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let picture = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
      window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
    }
    var pixels = [UInt8](repeating: 0, count: width * height)
    let context = try XCTUnwrap(CGContext(
      data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
    ))
    try context.draw(XCTUnwrap(picture.cgImage), in: window.bounds)
    let rows = (0 ..< height).filter { row in pixels[row * width ..< (row + 1) * width].contains { $0 > 200 } }
    return try XCTUnwrap(rows.first) ... XCTUnwrap(rows.last)
  }
}
