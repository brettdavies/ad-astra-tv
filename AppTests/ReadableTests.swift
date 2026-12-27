import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import SwiftUI
import XCTest

@MainActor
final class ReadableTests: ImageStoreTestCase {
  private struct Drawing {
    let width: Int
    let height: Int
    private let pixels: [UInt8]

    init(_ image: CGImage) throws {
      width = image.width
      height = image.height
      var bytes = [UInt8](repeating: 0, count: width * height)
      let context = try XCTUnwrap(CGContext(
        data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
      ))
      context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
      pixels = bytes
    }

    func value(x: Int, y: Int) -> Double { Double(pixels[y * width + x]) / 255 }
  }

  func testTheCountdownsTextReadsOverWhiteFootageToTheEndOfItsLongestLine() async throws {
    let server = try await PictureServer(serving: png(.white))
    defer { server.stop() }
    let video = Video(id: "white", kind: .broadcast, title: "", description: "", date: .now, images: VideoImages(wide: server.url))
    var shown: Video?
    let binding = Binding(get: { shown }, set: { shown = $0 })
    let host = UIHostingController(rootView: CountdownPicture(video: video, look: .countdown, shown: binding))
    let window = try UIWindow(windowScene: XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene))
    window.rootViewController = host
    window.isHidden = false
    let isLoaded = await waitUntil { shown != nil }
    XCTAssertTrue(isLoaded, "the picture did not load")
    try await Task.sleep(for: .milliseconds(300))

    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let picture = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
      window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
    }
    let drawing = try Drawing(XCTUnwrap(picture.cgImage))
    XCTAssertGreaterThan(drawing.value(x: 1900, y: 300), 0.3, "the white picture is not on screen")
    for x in [90, 700, 1100, 1375] {
      let back = drawing.value(x: x, y: 450)
      for tone in [TextTone.supporting, .unheard] {
        let text = tone.opacity * 0.945 + (1 - tone.opacity) * back
        let ratio = (Self.light(text) + 0.05) / (Self.light(back) + 0.05)
        XCTAssertGreaterThanOrEqual(ratio, 4.5, "\(tone) text \(x) points in")
      }
    }
  }

  private static func light(_ value: Double) -> Double {
    value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
  }

  func testLiveSitsMidwayDownItsBadgeInALineOfOtherTextAtEveryTextSize() throws {
    for size in [DynamicTypeSize.large, .accessibility5] {
      let renderer = ImageRenderer(content: LiveBadge().typeStyle(.callout).dynamicTypeSize(size))
      renderer.scale = 2
      let drawing = try Drawing(XCTUnwrap(renderer.cgImage))
      let dark = (0 ..< drawing.height).filter { row in
        (24 ..< drawing.width - 24).contains { drawing.value(x: $0, y: row) < 0.4 }
      }
      let above = try XCTUnwrap(dark.first)
      let below = try drawing.height - 1 - XCTUnwrap(dark.last)
      XCTAssertEqual(above, below, accuracy: 4, "\(size), half points above and below the letters")
    }
  }
}
