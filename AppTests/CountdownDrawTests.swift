import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import SwiftUI
import XCTest

@MainActor
final class CountdownDrawTests: ImageStoreTestCase {
  private struct Drawing {
    let width: Int
    let pixels: [UInt8]

    /// The lines of text from the top: where each starts and ends, and its left edge.
    var lines: [(rows: Range<Int>, left: Int)] {
      let ink = stride(from: 0, to: pixels.count, by: width).map { row in pixels[row ..< row + width].firstIndex { $0 > 90 }.map { $0 - row } }
      let ranges = IndexSet(ink.indices.filter { ink[$0] != nil }).rangeView
      return ranges.filter { $0.count > 6 }.map { ($0, ink[$0].compactMap(\.self).min() ?? 0) }
    }
  }

  /// The empty columns between the glyphs of one line.
  private func gaps(in drawing: Drawing, rows: Range<Int>) -> [Int] {
    let ink = IndexSet((0 ..< drawing.width).filter { x in rows.contains { drawing.pixels[$0 * drawing.width + x] > 90 } })
    let glyphs = Array(ink.rangeView)
    return zip(glyphs, glyphs.dropFirst()).map { $1.lowerBound - $0.upperBound }
  }

  func testTheSpaceAfterANarrowDigitIsNoWiderThanBetweenTheOthers() throws {
    let drawing = try draw(remaining: 5425)
    let gaps = gaps(in: drawing, rows: drawing.lines[1].rows)
    XCTAssertEqual(gaps.count, 6, "1:30:25 is seven glyphs")
    XCTAssertLessThan(try Double(XCTUnwrap(gaps.max())), try 1.6 * Double(XCTUnwrap(gaps.min())), "\(gaps)")
  }

  private func draw(
    size: DynamicTypeSize = .large, remaining: Double = 18729, state: NextLaunch.State? = nil
  ) throws -> Drawing {
    let now = Date(timeIntervalSince1970: 1_798_056_000)
    let words = CountdownWords.make(
      for: state ?? .ticking(remaining: remaining, planned: now), plannedLine: "Planned", now: now, calendar: .autoupdatingCurrent
    )
    let view = CountdownClock(words: words)
      .frame(width: 1300, height: 700, alignment: .leading).padding(.leading, 80).background(.black).dynamicTypeSize(size)
    let image = try XCTUnwrap(ImageRenderer(content: view).cgImage)
    var pixels = [UInt8](repeating: 0, count: image.width * image.height)
    let context = try XCTUnwrap(CGContext(
      data: &pixels, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width,
      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
    ))
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    return Drawing(width: image.width, pixels: pixels)
  }

  func testWordsInTheClocksPlaceAreAsBrightAsTheClock() throws {
    let words = try XCTUnwrap(draw(state: .hold).pixels.max())
    XCTAssertEqual(words, try XCTUnwrap(draw().pixels.max()))
  }

  func testTheDigitsSitMidwayBetweenTheLinesAndStartAtTheirLeftEdge() throws {
    for size in [DynamicTypeSize.large, .accessibility5] {
      let lines = try draw(size: size).lines
      XCTAssertEqual(lines.count, 3)
      let (above, below) = (lines[1].rows.lowerBound - lines[0].rows.upperBound, lines[2].rows.lowerBound - lines[1].rows.upperBound)
      XCTAssertEqual(above, below, accuracy: 6, "the gaps, \(size)")
      XCTAssertEqual(lines[1].left, lines[0].left, accuracy: 4, "the left edges, \(size)")
    }
  }
}
