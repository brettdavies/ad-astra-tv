import CoreGraphics
import UIKit
import XCTest

@MainActor
final class GlassContrastTests: XCTestCase {
  private static let required = 4.5
  private static let screenWidth: CGFloat = 1920
  private static let inset: CGFloat = 32
  private static let endWidth: CGFloat = 28
  private static let rimGap: CGFloat = 6
  private static let samples = ["glass.white", "glass.black", "glass.stripes"]

  override func setUp() async throws {
    continueAfterFailure = false
  }

  func testLiftoffReadsAtTheRequiredContrastOverWhiteBlackAndStripes() throws {
    try measureEverySample(arguments: [], shot: "glass-default")
  }

  func testLiftoffReadsAtTheRequiredContrastWithIncreaseContrast() throws {
    try measureEverySample(arguments: ["-AATContrast", "YES"], shot: "glass-contrast")
  }

  private func measureEverySample(arguments: [String], shot name: String) throws {
    let app = XCUIApplication()
    app.launchArguments = ["-AATPreview", "styles"] + arguments
    app.launch()
    XCTAssertTrue(app.staticTexts["holdsTimers"].appears(within: 15), "the preview did not open")
    let frames = Self.samples.map { app.descendants(matching: .any)[$0] }
    for (id, element) in zip(Self.samples, frames) {
      XCTAssertTrue(element.appears(within: 10), "no \(id) sample")
    }

    let screenshot = XCUIScreen.main.screenshot()
    let attachment = XCTAttachment(screenshot: screenshot)
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
    let bitmap = try Bitmap(screenshot.image)
    let scale = CGFloat(bitmap.width) / Self.screenWidth

    for (id, element) in zip(Self.samples, frames) {
      let frame = element.frame
      XCTAssertEqual(frame.height, 66, accuracy: 2, "\(id) is not one capsule: \(frame)")
      XCTAssertGreaterThan(frame.width, 2 * Self.inset + 40, "\(id) is only the text: \(frame)")
      let background = max(
        bitmap.brightest(in: leftEnd(of: frame), scale: scale), bitmap.brightest(in: rightEnd(of: frame), scale: scale)
      )
      let text = bitmap.brightest(in: middle(of: frame), scale: scale)
      let ratio = (text + 0.05) / (background + 0.05)
      XCTContext.runActivity(named: String(format: "%@ background %.4f text %.4f contrast %.2f", id, background, text, ratio)) { _ in }
      XCTAssertLessThan(background, text, "\(id): the background is as light as the text")
      XCTAssertGreaterThanOrEqual(ratio, Self.required, "\(id): contrast \(ratio)")
    }
  }

  private func leftEnd(of frame: CGRect) -> CGRect {
    CGRect(x: frame.minX + Self.rimGap, y: frame.midY - 3, width: Self.endWidth - Self.rimGap, height: 6)
  }

  private func rightEnd(of frame: CGRect) -> CGRect {
    CGRect(x: frame.maxX - Self.endWidth, y: frame.midY - 3, width: Self.endWidth - Self.rimGap, height: 6)
  }

  private func middle(of frame: CGRect) -> CGRect {
    CGRect(x: frame.minX + Self.inset, y: frame.minY + 12, width: frame.width - 2 * Self.inset, height: frame.height - 24)
  }
}

private struct Bitmap {
  struct Unreadable: Error {}

  let width: Int
  let height: Int
  private let bytes: [UInt8]

  init(_ image: UIImage) throws {
    guard let cgImage = image.cgImage, let space = CGColorSpace(name: CGColorSpace.sRGB) else { throw Unreadable() }
    let columns = cgImage.width
    let rows = cgImage.height
    var pixels = [UInt8](repeating: 0, count: columns * rows * 4)
    let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
      guard let context = CGContext(
        data: buffer.baseAddress, width: columns, height: rows, bitsPerComponent: 8, bytesPerRow: columns * 4,
        space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
      ) else { return false }
      context.draw(cgImage, in: CGRect(x: 0, y: 0, width: columns, height: rows))
      return true
    }
    guard drawn else { throw Unreadable() }
    width = columns
    height = rows
    bytes = pixels
  }

  func brightest(in points: CGRect, scale: CGFloat) -> Double {
    let columns = max(0, Int(points.minX * scale)) ..< min(width, Int((points.maxX * scale).rounded(.up)))
    let rows = max(0, Int(points.minY * scale)) ..< min(height, Int((points.maxY * scale).rounded(.up)))
    var best = 0.0
    for row in rows {
      for column in columns {
        best = max(best, luminance(row: row, column: column))
      }
    }
    return best
  }

  private func luminance(row: Int, column: Int) -> Double {
    let start = (row * width + column) * 4
    let linear = (0 ..< 3).map { channel -> Double in
      let value = Double(bytes[start + channel]) / 255
      return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }
    return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
  }
}
