import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import AVKit
import Observation
import SwiftUI
import UIKit
import XCTest

@MainActor
final class PlayerModelMetadataTests: XCTestCase {
  func testTheInfoPanelGivesTheDescriptionAndThenTheFactsFromTheStart() throws {
    let fixture = try PlayerFixture.make(test: self)
    fixture.startAndAttach()
    let facts = PlayerMetadata.facts(for: .recorded)
    XCTAssertEqual(fixture.model.metadata.description, "About the recording.\n" + facts)
    XCTAssertTrue(facts.hasPrefix("Streamed live "))
    XCTAssertFalse(facts.contains("ago"))
    XCTAssertEqual(fixture.model.metadata.date, Video.recorded.date)
    XCTAssertEqual(fixture.model.metadata.title, "A recording")
  }

  func testALiveVideoFactsLineSaysItStarted() {
    XCTAssertTrue(PlayerMetadata.facts(for: .live).hasPrefix("Live now, started "))
  }

  func testWhileInfoIsHeldBackTheMinutesBehindStayInTheBar() {
    let metadata = PlayerMetadata(video: .live, subtitle: nil, behind: "2 min behind", holdsBack: true)
    XCTAssertEqual(metadata.subtitle, "2 min behind")
  }

  func testTitleAndDescriptionLoseControlAndDirectionCharactersAndAreCapped() {
    let video = Video(
      id: "x", title: "Line\none\u{202E}evil" + String(repeating: "t", count: 500),
      description: "A\u{200B}B\tC" + String(repeating: "d", count: 5000),
      date: Date(timeIntervalSince1970: 1_800_000_000), state: .ended,
      streamURL: URL(string: "https://video.twimg.com/x.m3u8")
    )
    let metadata = PlayerMetadata(video: video, subtitle: nil)
    XCTAssertTrue(metadata.title.hasPrefix("Line oneevil"))
    XCTAssertEqual(metadata.title.count, PlayerMetadata.titleLimit)
    let explanation = metadata.description?.split(separator: "\n", maxSplits: 1).first.map(String.init) ?? ""
    XCTAssertTrue(explanation.hasPrefix("AB C"))
    XCTAssertEqual(explanation.count, PlayerMetadata.explanationLimit)
  }
}
