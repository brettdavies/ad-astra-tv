import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import AVKit
import Observation
import SwiftUI
import UIKit
import XCTest

@MainActor
final class PlayerModelArtworkTests: XCTestCase {
  private func video(withPicture picture: URL?) -> Video {
    var video = Video.recorded
    video.images = VideoImages(wide: picture)
    return video
  }

  private func artworkItems(_ metadata: PlayerMetadata) -> [AVMetadataItem] {
    metadata.externalMetadata.filter { $0.identifier == .commonIdentifierArtwork }
  }

  func testThePictureBecomesTheArtworkOnceItHasLoaded() async throws {
    let picture = Data([1, 2, 3])
    let asked = AddressLog()
    let wide = try XCTUnwrap(URL(string: "https://catalog.example/wide.png"))
    let fixture = try PlayerFixture.make(
      video: video(withPicture: wide),
      loadArtwork: { url in
        asked.record(url)
        return picture
      }, test: self
    )
    XCTAssertTrue(artworkItems(fixture.model.metadata).isEmpty)

    fixture.model.start()
    let loaded = await waitUntil { fixture.model.metadata.artwork == picture }
    XCTAssertTrue(loaded, "the picture never reached the metadata")
    let item = try XCTUnwrap(artworkItems(fixture.model.metadata).first)
    let value = try await item.load(.value) as? Data
    XCTAssertEqual(value, picture)
    XCTAssertEqual(asked.addresses, [wide])
  }

  func testAMissingPictureMeansNoArtwork() async throws {
    let fixture = try PlayerFixture.make(
      video: video(withPicture: URL(string: "https://catalog.example/gone.png")), loadArtwork: { _ in nil }, test: self
    )
    fixture.startAndAttach()
    await fixture.tick(3)
    XCTAssertNil(fixture.model.metadata.artwork)
    XCTAssertTrue(artworkItems(fixture.model.metadata).isEmpty)
  }

  func testAVideoWithoutAPictureAsksForNone() async throws {
    let asked = AddressLog()
    let fixture = try PlayerFixture.make(
      video: video(withPicture: nil),
      loadArtwork: { url in
        asked.record(url)
        return Data([9])
      }, test: self
    )
    fixture.startAndAttach()
    await fixture.tick(3)
    XCTAssertTrue(asked.addresses.isEmpty)
    XCTAssertNil(fixture.model.metadata.artwork)
  }
}
