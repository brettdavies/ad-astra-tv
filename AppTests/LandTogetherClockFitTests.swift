import AdAstraCore
@testable import AdAstraTV
import SwiftUI
import XCTest

@MainActor
final class LandTogetherClockFitTests: XCTestCase {
  private let frame = TileRect(x: 300, y: 20, width: 380, height: 46)
  private let mode = TogetherMode.land(.booster)

  private func ink(_ content: some View) throws -> CGRect {
    let view = content
      .environment(\.dynamicTypeSize, .accessibility5)
      .frame(width: 1000, height: 140, alignment: .topLeading)
      .background(Color.black)
    let renderer = ImageRenderer(content: view)
    renderer.scale = 1
    let image = try XCTUnwrap(renderer.cgImage)
    let (width, height) = (image.width, image.height)
    var pixels = [UInt8](repeating: 0, count: width * height * 4)
    try pixels.withUnsafeMutableBytes { bytes in
      let context = try XCTUnwrap(CGContext(
        data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
      ))
      context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    }
    var box = CGRect.null
    for y in 0 ..< height {
      for x in 0 ..< width where pixels[(y * width + x) * 4] > 128 {
        box = box.union(CGRect(x: x, y: y, width: 1, height: 1))
      }
    }
    XCTAssertFalse(box.isNull, "nothing was drawn")
    return box
  }

  private func fitted(_ seconds: Double) throws -> CGRect {
    let clock = SharedClock()
    clock.update(seconds: seconds, names: [:], clocks: [:], mode: mode, usesTerms: true)
    return try ink(SharedClockView(clock: clock, frame: frame))
  }

  private func natural(_ seconds: Double) throws -> CGRect {
    try ink(
      Text(TogetherRules.clockText(seconds, mode: mode, usesTerms: true))
        .typeStyle(.headline)
        .foregroundStyle(Palette.coolWhite)
        .fixedSize()
        .offset(x: frame.x, y: frame.y)
    )
  }

  func testTheLongestClockShrinksToItsFrameAtTheLargestTextInsteadOfBeingCut() throws {
    let seconds = Double(23 * 3600 + 59 * 60 + 59)
    XCTAssertEqual(TogetherRules.clockText(seconds, mode: mode, usesTerms: true), "23:59:59 after landing")
    let whole = try natural(seconds)
    let shown = try fitted(seconds)
    XCTAssertGreaterThan(whole.width, frame.width, "the longest clock fits without shrinking, so this proves nothing")
    let inset = TogetherRules.clockInset(mode: mode, usesTerms: true)
    XCTAssertGreaterThanOrEqual(shown.minX, frame.x + inset - 1)
    XCTAssertLessThanOrEqual(shown.maxX, frame.x + frame.width - inset + 1)
    XCTAssertEqual(shown.height / whole.height, shown.width / whole.width, accuracy: 0.05, "the text is cut, not shrunk")
  }

  func testAClockThatFitsIsNotShrunk() throws {
    let seconds = 2.0
    XCTAssertEqual(TogetherRules.clockText(seconds, mode: mode, usesTerms: true), "Landing")
    let whole = try natural(seconds)
    XCTAssertLessThan(whole.width, frame.width)
    XCTAssertEqual(try fitted(seconds).height / whole.height, 1, accuracy: 0.05)
  }
}
