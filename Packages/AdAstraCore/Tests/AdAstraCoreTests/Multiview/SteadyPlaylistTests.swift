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

  func testRelativeAddressesBecomeFullOnes() throws {
    let original = list([("10:00:00.000", "0.ts"), (nil, "/c/1.ts"), (nil, "https://other.example/2.ts")])
      .replacingOccurrences(of: "#EXTM3U", with: "#EXTM3U\n#EXT-X-MAP:URI=\"init.mp4\",BYTERANGE=\"8@0\"")
    let fixed = try FixedPoint(date: date("10:00:00.000"), clock: 0)

    let steady = try XCTUnwrap(SteadyPlaylist(original, fixedPoint: fixed, base: base))

    let lines = steady.text.split(separator: "\n").map(String.init)
    XCTAssertEqual(lines.filter { !$0.hasPrefix("#") }, [
      "https://video.example/a/b/0.ts", "https://video.example/c/1.ts", "https://other.example/2.ts",
    ])
    XCTAssertTrue(lines.contains("#EXT-X-MAP:URI=\"https://video.example/a/b/init.mp4\",BYTERANGE=\"8@0\""), steady.text)
  }

  func testAListWithoutDatesGivesNoResult() throws {
    let fixed = try FixedPoint(date: date("10:00:00.000"), clock: 0)
    XCTAssertNil(SteadyPlaylist(list([(nil, "0.ts")]), fixedPoint: fixed, base: base))
  }
}
