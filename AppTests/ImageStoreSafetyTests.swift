@testable import AdAstraTV
import UIKit
import XCTest

final class ImageStoreSafetyTests: ImageStoreTestCase {
  private let limit = 20 * 1024 * 1024
  private let origin = URL(string: "https://pictures.invalid/a.png")!
  private let sameHost = URL(string: "https://pictures.invalid/b.png")!
  private let otherHost = URL(string: "https://elsewhere.invalid/a.png")!

  func testRedirectWithinTheSameHostLoadsThePicture() async throws {
    let store = try makeStore(protocolClasses: [StubPictures.self])
    StubPictures.reset([.redirect(to: sameHost), .init(status: 200, body: png(.blue))])

    let image = await store.image(at: origin, maxPixelSize: 64)

    XCTAssertNotNil(image)
    XCTAssertEqual(StubPictures.requested, [origin, sameHost])
  }

  func testRedirectToAnotherHostShowsNoPictureAndOnlyTheOriginIsAskedForOnceMore() async throws {
    let store = try makeStore(protocolClasses: [StubPictures.self])
    StubPictures.reset([.redirect(to: otherHost), .redirect(to: otherHost), .init(status: 200, body: png(.blue))])

    let image = await store.image(at: origin, maxPixelSize: 64)

    XCTAssertNil(image)
    XCTAssertEqual(StubPictures.requested, [origin, origin])
  }

  func testPictureOfExactlyTheLimitLoadsWithoutAnAnnouncedLength() async throws {
    let store = try makeStore(protocolClasses: [StubPictures.self])
    StubPictures.reset([.init(status: 200, body: padded(png(.blue), to: limit))])

    let image = await store.image(at: origin, maxPixelSize: 64)

    XCTAssertNotNil(image)
  }

  func testPictureOneByteOverTheLimitShowsNoneWithoutAnAnnouncedLengthAndIsNotAskedForAgain() async throws {
    let store = try makeStore(protocolClasses: [StubPictures.self])
    StubPictures.reset([.init(status: 200, body: padded(png(.blue), to: limit + 1))])

    let image = await store.image(at: origin, maxPixelSize: 64)

    XCTAssertNil(image)
    XCTAssertEqual(StubPictures.served, 1)
  }

  func testPictureOfExactlyTheLimitLoadsWithAnAnnouncedLength() async throws {
    let store = try makeStore(protocolClasses: [StubPictures.self])
    let body = padded(png(.blue), to: limit)
    StubPictures.reset([.init(status: 200, body: body, headers: ["Content-Length": "\(limit)"])])

    let image = await store.image(at: origin, maxPixelSize: 64)

    XCTAssertNotNil(image)
  }

  func testPictureAnnouncedOneByteOverTheLimitShowsNoneAndIsNotAskedForAgain() async throws {
    let store = try makeStore(protocolClasses: [StubPictures.self])
    let reply = StubPictures.Reply(status: 200, body: png(.blue), headers: ["Content-Length": "\(limit + 1)"])
    StubPictures.reset([reply, .init(status: 200, body: png(.blue))])

    let image = await store.image(at: origin, maxPixelSize: 64)

    XCTAssertNil(image)
    XCTAssertEqual(StubPictures.served, 1)
  }

  func testCompressedPictureShowsNoneAndIsNotAskedForAgain() async throws {
    let store = try makeStore(protocolClasses: [StubPictures.self])
    let reply = StubPictures.Reply(status: 200, body: png(.blue), headers: ["Content-Encoding": "gzip"])
    StubPictures.reset([reply, .init(status: 200, body: png(.blue))])

    let image = await store.image(at: origin, maxPixelSize: 64)

    XCTAssertNil(image)
    XCTAssertEqual(StubPictures.served, 1)
  }

  func testSecondRequestForAPictureSendsNoRequest() async throws {
    let server = try await PictureServer(serving: png(.blue))
    addTeardownBlock { server.stop() }
    let store = try makeStore()

    let first = await store.image(at: server.url, maxPixelSize: 64)
    let second = await store.image(at: server.url, maxPixelSize: 64)

    XCTAssertNotNil(first)
    XCTAssertNotNil(second)
    XCTAssertEqual(server.requests, 1)
  }

  private func padded(_ picture: Data, to size: Int) -> Data {
    picture + Data(count: size - picture.count)
  }
}
