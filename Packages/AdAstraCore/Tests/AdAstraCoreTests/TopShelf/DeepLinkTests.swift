@testable import AdAstraCore
import XCTest

final class DeepLinkTests: XCTestCase {
  typealias Shelf = ShelfFixture

  func testEachKindIsReadBackAsItWasWritten() throws {
    for link in [DeepLink.open, .play("a"), .video("a"), .countdown("a"), .together("a", "b")] {
      XCTAssertEqual(try DeepLink(url: XCTUnwrap(link.url)), link)
    }
  }

  func testLinkParsing() throws {
    let cases: [(String, DeepLink?)] = [
      ("adastratv://open", .open), ("ADASTRATV://OPEN", .open), ("adastratv://play/abc-1", .play("abc-1")),
      ("adastratv://video/x_y-z", .video("x_y-z")), ("adastratv://countdown/launch-2", .countdown("launch-2")),
      ("adastratv://play", .open), ("adastratv://play/", .open), ("adastratv://play/a/b", .open),
      ("adastratv://play/a%20b", .open), ("adastratv://elsewhere/abc", .open), ("adastratv://user@play/abc", .open),
      ("adastratv://play/https://evil.example/x.m3u8", .open),
      ("adastratv://play/https%3A%2F%2Fevil.example", .open),
      ("adastratv://play/abc?stream=https://evil.example/x", .play("abc")),
      ("adastratv://play/\(String(repeating: "a", count: 64))", .play(String(repeating: "a", count: 64))),
      ("adastratv://play/\(String(repeating: "a", count: 65))", .open), ("adastratv://play/a.b", .open),
      ("adastratv://together/a/b", .together("a", "b")), ("adastratv://together", .open),
      ("adastratv://together/a", .open), ("adastratv://together/a/b/c", .open),
      ("adastratv://together/a/b%20c", .open), ("adastratv://together/a/..", .open),
      ("https://example.com/play/abc", nil), ("other://open", nil),
    ]
    for (text, expected) in cases {
      XCTAssertEqual(try DeepLink(url: XCTUnwrap(URL(string: text))), expected, text)
    }
  }

  func testEveryLinkTheShelfBuildsIsOneTheAppReadsAsTheSameThing() {
    let past = Shelf.past(2)
    let clip = Shelf.video("clip", minutesAgo: 90, kind: .postedVideo)
    let next = Shelf.launch("next", at: "2026-12-23T20:02:00Z")
    let items = Shelf.items(
      Shelf.catalog([Shelf.video("now", live: true), clip] + past.videos, launches: [next] + past.launches)
    )
    let playMoreSelect: [String: [DeepLink?]] = [
      "live-now": [.play("now"), .video("now"), .play("now")],
      "launch-next": [nil, .countdown("next"), .countdown("next")],
      "video-clip": [.play("clip"), .video("clip"), .play("clip")],
      "together-b1-b2": [.together("b1", "b2"), .together("b1", "b2"), .together("b1", "b2")],
      "video-b1": [.play("b1"), .video("b1"), .video("b1")],
      "video-b2": [.play("b2"), .video("b2"), .video("b2")],
    ]
    XCTAssertEqual(Set(items.map(\.identifier)), Set(playMoreSelect.keys))
    for item in items {
      let read = [item.playLink, item.moreInfoLink, item.selectLink].map { $0.flatMap { DeepLink(url: $0) } }
      XCTAssertEqual(read, playMoreSelect[item.identifier], item.identifier)
    }
  }
}
