@testable import AdAstraCore
import XCTest

final class ReconnectorAddressTests: XCTestCase {
  private let plain = URL(string: ReconnectorAddressTests.address("plain"))!
  private let captioned = URL(string: ReconnectorAddressTests.address("captioned"))!

  private static func address(_ name: String) -> String {
    "https://\(StreamHosts.broadcastHosts[1])/\(name).m3u8"
  }

  private func video(captioned: Bool = true, plain hasPlain: Bool = true) -> Video {
    Video(
      id: "a", kind: .postedVideo, title: "A", description: "", date: Date(timeIntervalSince1970: 0),
      streamURL: hasPlain ? plain : nil, captionedStreamURL: captioned ? self.captioned : nil
    )
  }

  func testTheCaptionedAddressComesFirst() {
    XCTAssertEqual(StreamAddress().url(for: video()), captioned)
  }

  func testTheAddressWithoutCaptionsIsThePlainOne() {
    XCTAssertEqual(StreamAddress().url(for: video(captioned: false)), plain)
  }

  func testAStreamThatNeverStartedMovesEveryLaterTryToThePlainAddress() {
    var address = StreamAddress()
    address.failed(beforeStart: true, closedByRedirect: false)
    XCTAssertEqual(address.url(for: video()), plain)
  }

  func testAStreamTheRedirectCheckClosedMovesEveryLaterTryToThePlainAddress() {
    var address = StreamAddress()
    address.failed(beforeStart: false, closedByRedirect: true)
    XCTAssertEqual(address.url(for: video()), plain)
  }

  func testAFailureAfterTheStartKeepsTheCaptions() {
    var address = StreamAddress()
    address.failed(beforeStart: false, closedByRedirect: false)
    XCTAssertEqual(address.url(for: video()), captioned)
  }

  func testTheNewestVideoSuppliesTheAddress() {
    var address = StreamAddress()
    address.failed(beforeStart: false, closedByRedirect: true)
    var newer = video()
    newer.streamURL = URL(string: ReconnectorAddressTests.address("newer"))
    XCTAssertEqual(address.url(for: newer), newer.streamURL)
  }

  func testWithOnlyACaptionedAddressThatIsUsedEvenAfterAFailure() {
    var address = StreamAddress()
    address.failed(beforeStart: true, closedByRedirect: true)
    XCTAssertEqual(address.url(for: video(plain: false)), captioned)
  }

  func testNoAddressAtAll() {
    XCTAssertNil(StreamAddress().url(for: video(captioned: false, plain: false)))
  }
}
