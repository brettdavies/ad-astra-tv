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

  func testTheCountdownsTextReadsOverAWhitePhotoToTheEndOfItsLongestLine() async throws {
    let server = try await PictureServer(serving: png(.white))
    defer { server.stop() }
    for (size, end) in [(DynamicTypeSize.large, 780), (.accessibility5, 980)] {
      var shown: CountdownImage?
      let binding = Binding(get: { shown }, set: { shown = $0 })
      let page = CountdownPicture(picture: .photo(Photo(id: "white", url: server.url, credit: "")), shown: binding)
      let drawing = try await drawing(of: page.dynamicTypeSize(size)) { shown != nil }
      for x in [90, 500, end - 1] {
        assertReads(.unheard, over: drawing.value(x: x, y: 1010), "text \(x) points in, \(size)")
      }
      XCTAssertGreaterThan(drawing.value(x: end + 340, y: 1010), 0.95, "the shade does not end, \(size)")
    }
  }

  func testTheGallerysTextReadsOverWhiteFootageToItsLastCorner() async throws {
    let server = try await PictureServer(serving: png(.white))
    defer { server.stop() }
    let images = VideoImages(wide: server.url, small: server.url)
    let video = Video(id: "white", kind: .broadcast, title: "", description: "", date: .now, images: images)
    for text in [CGRect(x: 80, y: 340, width: 420, height: 192), CGRect(x: 80, y: 174, width: 1400, height: 358)] {
      let drawing = try await drawing(of: GalleryBackdrop(video: video, textFrame: text)) { server.requests > 1 }
      XCTAssertGreaterThan(drawing.value(x: 1860, y: 215), 0.9, "the clear area at the right is dark")
      for (x, y) in [(text.minX, text.minY), (text.maxX, text.minY), (text.maxX, text.maxY)] {
        assertReads(.supporting, over: drawing.value(x: Int(x), y: Int(y) + 1), "text at \(x), \(y)")
      }
    }
  }

  private func assertReads(_ tone: TextTone, over back: Double, _ message: String) {
    let text = tone.opacity * 0.945 + (1 - tone.opacity) * back
    XCTAssertGreaterThanOrEqual((Self.light(text) + 0.05) / (Self.light(back) + 0.05), 4.5, message)
  }

  private func drawing(of view: some View, once isLoaded: () -> Bool) async throws -> Drawing {
    let window = try UIWindow(windowScene: XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene))
    window.rootViewController = UIHostingController(rootView: view)
    window.isHidden = false
    let ok = await waitUntil { isLoaded() }
    XCTAssertTrue(ok, "the picture did not load")
    try await Task.sleep(for: .milliseconds(800))
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let picture = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
      window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
    }
    return try Drawing(XCTUnwrap(picture.cgImage))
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
