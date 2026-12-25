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
  func testTheGuestLineIsAlwaysSetAndTheExplanationFollowsThePreference() async throws {
    let fixture = try PlayerFixture.make(test: self)
    fixture.startAndAttach()
    let facts = PlayerMetadata.facts(for: .recorded)
    XCTAssertEqual(fixture.model.metadata.description, facts)
    XCTAssertTrue(facts.hasPrefix("Posted video, "))
    XCTAssertFalse(facts.contains("ago"))
    XCTAssertEqual(fixture.model.metadata.date, Video.recorded.date)
    XCTAssertEqual(fixture.model.metadata.title, "A recording")

    fixture.preferences.videoDescriptions = true
    await fixture.tick()
    XCTAssertEqual(fixture.model.metadata.description, facts + "\nAbout the recording.")

    fixture.preferences.videoDescriptions = false
    await fixture.tick()
    XCTAssertEqual(fixture.model.metadata.description, facts)
  }

  func testALiveVideoFactsLineSaysItStarted() {
    XCTAssertTrue(PlayerMetadata.facts(for: .live).hasPrefix("Live broadcast, started "))
  }

  func testTheFeatureSubtitleReachesTheMetadata() throws {
    let fixture = try PlayerFixture.make(test: self)
    ProbeFeature.offer.subtitle = "Behind live"
    fixture.startAndAttach()
    XCTAssertEqual(fixture.model.metadata.subtitle, "Behind live")
  }

  func testTitleAndDescriptionLoseControlAndDirectionCharactersAndAreCapped() {
    let video = Video(
      id: "x", kind: .postedVideo, title: "Line\none\u{202E}evil" + String(repeating: "t", count: 500),
      description: "A\u{200B}B\tC" + String(repeating: "d", count: 5000),
      date: Date(timeIntervalSince1970: 1_800_000_000), streamURL: URL(string: "https://video.twimg.com/x.m3u8")
    )
    let metadata = PlayerMetadata(video: video, subtitle: nil, showsExplanation: true)
    XCTAssertTrue(metadata.title.hasPrefix("Line oneevil"))
    XCTAssertEqual(metadata.title.count, PlayerMetadata.titleLimit)
    let explanation = metadata.description.split(separator: "\n", maxSplits: 1).last.map(String.init) ?? ""
    XCTAssertTrue(explanation.hasPrefix("AB C"))
    XCTAssertEqual(explanation.count, PlayerMetadata.explanationLimit)
  }
}
