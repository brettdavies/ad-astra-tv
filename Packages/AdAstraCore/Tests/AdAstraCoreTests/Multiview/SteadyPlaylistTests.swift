@testable import AdAstraCore
import XCTest

final class SteadyPlaylistTests: XCTestCase {
  private let base = URL(string: "https://video.example/a/b/video.m3u8")!

  private func date(_ time: String) throws -> Date {
    try Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse("2026-12-21T\(time)Z")
  }

  private func list(_ segments: [(time: String?, address: String)]) -> String {
    let lines = segments.flatMap { segment in
      (segment.time.map { ["#EXT-X-PROGRAM-DATE-TIME:2026-12-21T\($0)Z"] } ?? []) + ["#EXTINF:6.000,", segment.address]
    }
    return (["#EXTM3U"] + lines).joined(separator: "\n")
  }

  func testWanderingDatesGiveWayToTheSegmentLengthsCountedFromTheFixedPoint() throws {
    let original = list([("10:00:00.000", "0.ts"), ("10:00:06.700", "1.ts"), ("10:00:12.100", "2.ts")])
      .replacingOccurrences(of: "1.ts\n", with: "1.ts\n#EXT-X-DISCONTINUITY\n")
    let fixed = try FixedPoint(date: date("10:00:07.700"), clock: 100)

    let steady = try XCTUnwrap(SteadyPlaylist(original, fixedPoint: fixed, base: base))

    XCTAssertEqual(steady.fixedPlace, 7, accuracy: 0.001)
    // 12:00:00 is the shared clock's 0, so the video's start is 100 - 7 seconds after it. The only other date is after
    // the discontinuity, 12 seconds in.
    let dates = steady.text.split(separator: "\n").filter { $0.hasPrefix("#EXT-X-PROGRAM-DATE-TIME:") }
    XCTAssertEqual(dates, [
      "#EXT-X-PROGRAM-DATE-TIME:2026-01-01T12:01:33.000Z", "#EXT-X-PROGRAM-DATE-TIME:2026-01-01T12:01:45.000Z",
    ])
  }

  func testADateThatOccursTwiceAfterAJumpIsTakenAtItsLastPlace() throws {
    let original = list([("10:00:00.000", "0.ts"), ("10:00:06.000", "1.ts"), ("10:00:06.000", "2.ts")])
    let fixed = try FixedPoint(date: date("10:00:07.000"), clock: 0)

    let steady = try XCTUnwrap(SteadyPlaylist(original, fixedPoint: fixed, base: base))

    XCTAssertEqual(steady.fixedPlace, 13, accuracy: 0.001)
  }

  func testADateBetweenSegmentsEndsTheEarlierOneAndADateAfterTheListHasAPlacePastItsEnd() throws {
    let original = list([("10:00:00.000", "0.ts"), (nil, "1.ts"), ("10:00:20.000", "2.ts")])

    let between = try FixedPoint(date: date("10:00:13.000"), clock: 0)
    XCTAssertEqual(SteadyPlaylist(original, fixedPoint: between, base: base)?.fixedPlace, 12)
    let after = try FixedPoint(date: date("10:00:30.000"), clock: 0)
    XCTAssertEqual(SteadyPlaylist(original, fixedPoint: after, base: base)?.fixedPlace, 22)
  }

  func testADateWithManyFractionDigitsIsRead() throws {
    let original = list([("10:00:00.5000000000000000000000000", "0.ts")])
    let fixed = try FixedPoint(date: date("10:00:01.500"), clock: 0)

    let steady = try XCTUnwrap(SteadyPlaylist(original, fixedPoint: fixed, base: base))

    XCTAssertEqual(steady.fixedPlace, 1, accuracy: 0.001)
  }

  /// The playlist's lines as a player reads them, with the names it defines filled in.
  private func read(_ text: String) -> [String] {
    var names: [String: String] = [:]
    return text.split(separator: "\n").map(String.init).map { line in
      let parts = line.split(separator: "\"").map(String.init)
      if line.hasPrefix("#EXT-X-DEFINE:NAME="), parts.count == 4 { names[parts[1]] = parts[3] }
      return names.reduce(line) { $0.replacingOccurrences(of: "{$\($1.key)}", with: $1.value) }
    }
  }

  private func steady(_ original: String) throws -> SteadyPlaylist {
    let fixed = try FixedPoint(date: date("10:00:00.000"), clock: 0)
    return try XCTUnwrap(SteadyPlaylist(original, fixedPoint: fixed, base: base))
  }

  func testEveryAddressStillLeadsToTheSamePlace() throws {
    let original = list([("10:00:00.000", "0.ts"), (nil, "/c/1.ts"), (nil, "https://other.example/2.ts")])
      .replacingOccurrences(of: "#EXTM3U", with: "#EXTM3U\n#EXT-X-MAP:URI=\"init.mp4\",BYTERANGE=\"8@0\"")

    let lines = try read(steady(original).text)

    XCTAssertEqual(lines.filter { !$0.hasPrefix("#") }, [
      "https://video.example/a/b/0.ts", "https://video.example/c/1.ts", "https://other.example/2.ts",
    ])
    XCTAssertTrue(lines.contains("#EXT-X-MAP:URI=\"https://video.example/a/b/init.mp4\",BYTERANGE=\"8@0\""), "\(lines)")
  }

  func testAnEscapedFolderAndASegmentWithAQueryLeadToTheSamePlace() throws {
    let folder = try XCTUnwrap(URL(string: "https://video.example/a%20b/c%7Bd/video.m3u8"))
    let fixed = try FixedPoint(date: date("10:00:00.000"), clock: 0)
    let original = list([("10:00:00.000", "0.ts?key=a%3Db&from=%2Fx"), (nil, "1.ts?key=a%2Fb")])

    let steady = try XCTUnwrap(SteadyPlaylist(original, fixedPoint: fixed, base: folder))

    XCTAssertEqual(read(steady.text).filter { !$0.hasPrefix("#") }, [
      "https://video.example/a%20b/c%7Bd/0.ts?key=a%3Db&from=%2Fx",
      "https://video.example/a%20b/c%7Bd/1.ts?key=a%2Fb",
    ])
  }

  func testALongListIsNoLargerThanTheOriginal() throws {
    let original = list((0 ..< 1000).map { ("10:00:00.000", "segment_\($0).ts") })

    let folder = try XCTUnwrap(URL(string: "https://video.example/\(String(repeating: "a", count: 300))/video.m3u8"))
    let fixed = try FixedPoint(date: date("10:00:00.000"), clock: 0)
    let steady = try XCTUnwrap(SteadyPlaylist(original, fixedPoint: fixed, base: folder))

    XCTAssertLessThanOrEqual(steady.text.utf8.count, original.utf8.count)
  }

  func testTheVersionIsAtLeastTheFirstWithNames() throws {
    for (given, written) in [("#EXT-X-VERSION:6\n", 8), ("#EXT-X-VERSION:10\n", 10), ("", 8)] {
      let original = list([("10:00:00.000", "0.ts")])
        .replacingOccurrences(of: "#EXTM3U\n", with: "#EXTM3U\n" + given)

      let versions = try steady(original).text.split(separator: "\n").filter { $0.hasPrefix("#EXT-X-VERSION:") }

      XCTAssertEqual(versions, ["#EXT-X-VERSION:\(written)"], given)
    }
  }

  func testAListWithNamesOfItsOwnGetsNoneAdded() throws {
    let own = "#EXT-X-DEFINE:NAME=\"b\",VALUE=\"part\""
    let original = list([("10:00:00.000", "{$b}.ts")]).replacingOccurrences(of: "#EXTM3U", with: "#EXTM3U\n" + own)

    let text = try steady(original).text

    XCTAssertEqual(text.split(separator: "\n").filter { $0.hasPrefix("#EXT-X-DEFINE:") }.map(String.init), [own])
    XCTAssertTrue(read(text).contains("https://video.example/a/b/part.ts"), text)
  }

  func testAListWithoutDatesGivesNoResult() throws {
    let fixed = try FixedPoint(date: date("10:00:00.000"), clock: 0)
    XCTAssertNil(SteadyPlaylist(list([(nil, "0.ts")]), fixedPoint: fixed, base: base))
  }
}
