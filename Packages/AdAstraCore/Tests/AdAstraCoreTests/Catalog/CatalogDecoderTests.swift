import XCTest

@testable import AdAstraCore

final class CatalogDecoderTests: XCTestCase {
  private typealias B = ManifestBuilder

  private func decode(_ data: Data, debug: Bool = false) throws -> Catalog {
    try CatalogDecoder(hosts: B.hosts(debug: debug)).decode(data)
  }

  func testDecodesEveryFieldOfAVideoAndALaunchEntry() throws {
    let video = B.video(
      "a1",
      [
        "shortTitle": "Short",
        "launchId": "l-1",
        "captionedStreamUrl": "\(B.serverRoot)/videos/a1/captions/master.m3u8",
      ])
    let launch: [String: Any] = [
      "id": "l-1", "title": "Mission", "shortTitle": "Short",
      "url": "\(B.serverRoot)/launches/l-1.json",
      "plannedLiftoffAt": "2026-12-24T01:02:03Z", "plannedPrecision": "minute",
    ]
    let catalog = try decode(B.manifest(videos: [video], launches: [launch]))
    XCTAssertEqual(catalog.generatedAt, B.date("2026-12-23T20:00:00Z"))
    XCTAssertEqual(catalog.refreshSeconds, 60)
    let decoded = try XCTUnwrap(catalog.videos.first)
    XCTAssertEqual(decoded.id, "a1")
    XCTAssertEqual(decoded.kind, .broadcast)
    XCTAssertEqual(decoded.state, .ended)
    XCTAssertEqual(decoded.shortTitle, "Short")
    XCTAssertEqual(decoded.durationSeconds, 3600)
    XCTAssertEqual(decoded.launchID, "l-1")
    XCTAssertEqual(decoded.streamURL?.absoluteString, B.broadcastStream)
    XCTAssertEqual(decoded.images.wide?.absoluteString, "\(B.serverRoot)/images/a1-wide.jpg")
    XCTAssertEqual(decoded.playbackURLs.map(\.absoluteString), [
      "\(B.serverRoot)/videos/a1/captions/master.m3u8", B.broadcastStream,
    ])
    let entry = try XCTUnwrap(catalog.launches.first)
    XCTAssertEqual(entry.shortTitle, "Short")
    XCTAssertEqual(entry.url?.absoluteString, "\(B.serverRoot)/launches/l-1.json")
    XCTAssertEqual(entry.plannedLiftoffAt, B.date("2026-12-24T01:02:03Z"))
    XCTAssertEqual(entry.plannedPrecision, .minute)
  }

  func testOneBrokenVideoAmongFiveLeavesFour() throws {
    var videos = (1...5).map { B.video("v\($0)") }
    videos[2]["date"] = "yesterday"
    let catalog = try decode(B.manifest(videos: videos))
    XCTAssertEqual(catalog.videos.map(\.id), ["v1", "v2", "v4", "v5"])
  }

  func testVideosWithMissingRequiredFieldsAreSkipped() throws {
    for field in ["id", "kind", "title", "description", "date"] {
      var broken = B.video("bad")
      broken[field] = nil
      let catalog = try decode(B.manifest(videos: [B.video("ok"), broken]))
      XCTAssertEqual(catalog.videos.map(\.id), ["ok"], field)
    }
  }

  func testUnknownVideoKindIsSkipped() throws {
    let catalog = try decode(
      B.manifest(videos: [B.video("a", ["kind": "podcast"]), B.video("b")]))
    XCTAssertEqual(catalog.videos.map(\.id), ["b"])
  }

  func testUnknownBroadcastStateIsSkipped() throws {
    let catalog = try decode(
      B.manifest(videos: [B.video("a", ["state": "paused"]), B.video("b", ["state": nil])]))
    XCTAssertTrue(catalog.videos.isEmpty)
  }

  func testUnknownEventKindReadsAsOther() throws {
    let kinds = try JSONDecoder().decode(
      [EventKind].self, from: Data(#"["stage-separation","land-catch","deploy","other","fireworks"]"#.utf8))
    XCTAssertEqual(kinds, [.stageSeparation, .landCatch, .deploy, .other, .other])
  }

  func testUnknownFieldsAreIgnored() throws {
    var video = B.video("a")
    video["colour"] = "red"
    let data = B.manifest(videos: [video], top: ["extra": ["nested": true]])
    XCTAssertEqual(try decode(data).videos.map(\.id), ["a"])
  }

  func testRepeatedIDsKeepTheFirst() throws {
    let first = B.video("a", ["title": "First"])
    let second = B.video("a", ["title": "Second"])
    let catalog = try decode(B.manifest(videos: [first, second, B.video("b")]))
    XCTAssertEqual(catalog.videos.map(\.title), ["First", "Title b"])
  }

  func testABadItemCannotClaimAnID() throws {
    let bad = B.video("a", ["streamUrl": "https://example.com/a.m3u8"])
    let good = B.video("a", ["title": "Good"])
    XCTAssertEqual(try decode(B.manifest(videos: [bad, good])).videos.map(\.title), ["Good"])
  }

  func testRepeatedLaunchIDsKeepTheFirst() throws {
    let one: [String: Any] = ["id": "l", "title": "One"]
    let two: [String: Any] = ["id": "l", "title": "Two"]
    XCTAssertEqual(try decode(B.manifest(launches: [one, two])).launches.map(\.title), ["One"])
  }

  func testIDsMustMatchTheContractPattern() throws {
    let ids = ["has space", "slash/inside", "", String(repeating: "a", count: 65), "ok_-9"]
    let videos = ids.map { B.video($0) }
    XCTAssertEqual(try decode(B.manifest(videos: videos)).videos.map(\.id), ["ok_-9"])
  }

  func testTimesMustBeWholeSecondsInUTC() throws {
    let times = ["2026-12-01T10:00:00.500Z", "2026-12-01T10:00:00+01:00", "2026-12-01", "2026-12-01T10:00:00Z"]
    let videos = times.enumerated().map { B.video("v\($0.offset)", ["date": $0.element]) }
    XCTAssertEqual(try decode(B.manifest(videos: videos)).videos.map(\.id), ["v3"])
  }

  func testFinishedVideoWithoutAStreamIsKept() throws {
    let ended = B.video("a", ["streamUrl": nil, "durationSeconds": nil])
    XCTAssertEqual(try decode(B.manifest(videos: [ended])).videos.first?.streamURL, nil)
  }

  func testLiveAndPostedVideosNeedAStream() throws {
    let live = B.video("a", ["state": "live", "streamUrl": nil, "durationSeconds": nil])
    let posted = B.video("b", ["kind": "posted-video", "state": nil, "streamUrl": nil])
    XCTAssertTrue(try decode(B.manifest(videos: [live, posted, B.video("c")])).videos.map(\.id) == ["c"])
  }

  func testNonPositiveDurationIsDropped() throws {
    let catalog = try decode(B.manifest(videos: [B.video("a", ["durationSeconds": 0])]))
    XCTAssertNil(catalog.videos.first?.durationSeconds)
  }

  func testPlannedLiftoffNeedsItsPrecision() throws {
    let lone: [String: Any] = ["id": "l", "title": "T", "plannedLiftoffAt": "2026-12-24T01:02:03Z"]
    let entry = try XCTUnwrap(try decode(B.manifest(launches: [lone])).launches.first)
    XCTAssertNil(entry.plannedLiftoffAt)
    XCTAssertNil(entry.plannedPrecision)
  }

  func testOutOfRangeRefreshSecondsAreKeptForTheStoreToClamp() throws {
    XCTAssertEqual(try decode(B.manifest(top: ["refreshSeconds": 2])).refreshSeconds, 2)
    XCTAssertEqual(try decode(B.manifest(top: ["refreshSeconds": 5000])).refreshSeconds, 5000)
  }

  func testRejectsAFileThatIsNotJSON() {
    for text in ["", "not json", "{\"schemaVersion\": 1", "[1, 2]", "42"] {
      XCTAssertThrowsError(try decode(Data(text.utf8)), text) { error in
        XCTAssertEqual(error as? CatalogError, .notJSON, text)
      }
    }
  }

  func testRejectsAMissingTopLevelField() {
    for field in ["generatedAt", "refreshSeconds", "videos", "launches"] {
      let data = B.manifest(top: [field: nil])
      XCTAssertThrowsError(try decode(data), field) { error in
        XCTAssertEqual(error as? CatalogError, .missingField(field), field)
      }
    }
  }

  func testRejectsATopLevelFieldOfTheWrongKind() {
    for (field, value) in [("videos", "none"), ("launches", 3), ("generatedAt", "soon"), ("refreshSeconds", "60")] as [(String, Any)] {
      XCTAssertThrowsError(try decode(B.manifest(top: [field: value])), field)
    }
  }

  func testRejectsAnyVersionButOne() {
    for version: Any? in [2, 0, "1", nil] {
      let data = B.manifest(top: ["schemaVersion": version])
      XCTAssertThrowsError(try decode(data), "\(String(describing: version))") { error in
        XCTAssertEqual(error as? CatalogError, .unsupportedVersion)
      }
    }
  }

  func testAFileWithNoVideosStillDecodes() throws {
    let catalog = try decode(B.manifest())
    XCTAssertTrue(catalog.videos.isEmpty)
    XCTAssertTrue(catalog.launches.isEmpty)
  }
}
