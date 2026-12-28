import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import SwiftUI
import XCTest

@MainActor
final class CountdownPictureTests: CountdownTestCase {
  private struct Page: View {
    @Bindable var countdown: CountdownModel

    var body: some View {
      CountdownPicture(video: countdown.picture, look: .countdown, turn: countdown.pictureTurn, shown: $countdown.shownPicture)
    }
  }

  /// How bright the clear part of the screen is, right of the words.
  private func light(in window: UIWindow) throws -> Double {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
      window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
    }
    let spot = try XCTUnwrap(image.cgImage?.cropping(to: CGRect(x: 1840, y: 520, width: 1, height: 1)))
    var pixel: UInt8 = 0
    let context = try XCTUnwrap(CGContext(
      data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 1,
      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
    ))
    context.draw(spot, in: CGRect(x: 0, y: 0, width: 1, height: 1))
    return Double(pixel) / 255
  }

  private func show(_ view: some View) throws -> UIWindow {
    let window = try UIWindow(windowScene: XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene))
    window.rootViewController = UIHostingController(rootView: view)
    window.isHidden = false
    addTeardownBlock { @MainActor in window.isHidden = true }
    return window
  }

  /// The address of a picture that loads without a server.
  private func saved(_ color: UIColor, at address: String = "\(Feed.root)/\(UUID().uuidString).png") throws -> String {
    let url = try XCTUnwrap(URL(string: address))
    let response = try XCTUnwrap(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: ["Cache-Control": "max-age=86400"]))
    ImageStore.shared.cache.storeCachedResponse(CachedURLResponse(response: response, data: png(color)), for: URLRequest(url: url))
    return url.absoluteString
  }

  /// Longer than a fade.
  private func waitForTheFade() async throws { try await Task.sleep(for: .milliseconds(1500)) }

  func testThePageStaysLitHoweverLongNobodyPressesAnything() async throws {
    let fixture = try AppFixture(test: self)
    var own = Feed.broadcast("show", of: "a", state: "upcoming")
    own["images"] = try ["wide": saved(.white)]
    let ok = await fixture.openWith([own], launches: [Feed.plannedLaunch("a", at: fixture.clock.addingTimeInterval(86400))])
    XCTAssertTrue(ok)
    fixture.model.handle(.countdown(launchID: "a"))
    let window = try show(CountdownScreen(model: fixture.model, launchID: "a"))
    try await waitForTheFade()
    XCTAssertGreaterThan(try light(in: window), 0.7, "the picture did not show")

    await fixture.pass(600)
    try await waitForTheFade()
    XCTAssertGreaterThan(try light(in: window), 0.7, "the page went dark")
  }

  func testWithNoPictureOfItsOwnItShowsTheNewestPastLaunchOfTheSameRocketAndSaysWhichItIs() async throws {
    let zone = NSTimeZone.default
    NSTimeZone.default = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
    defer { NSTimeZone.default = zone }
    func launch(_ id: String, _ rocket: String) -> [String: Any] { ["id": id, "title": "Launch \(id)", "rocket": rocket] }
    func video(_ id: String, daysAgo: Double, state: String = "ended", hasPicture: Bool = true) -> [String: Any] {
      var video = Feed.video(id, state: state, minutesAgo: daysAgo * 1440, launchID: id)
      if hasPicture { video["images"] = ["wide": "\(Feed.root)/\(id).jpg"] }
      return video
    }
    let past = [
      launch("older", "falcon-9"), launch("newer", "falcon-9"), launch("bare", "falcon-9"), launch("other", "starship"),
      launch("soon", "falcon-9"),
    ]
    let videos = [
      video("a", daysAgo: -1, state: "upcoming", hasPicture: false), video("soon", daysAgo: -2, state: "upcoming"),
      video("other", daysAgo: 1),
      video("bare", daysAgo: 2, hasPicture: false), video("newer", daysAgo: 6), video("older", daysAgo: 9),
    ]
    let bed = try await open([("a", 86000)], videos: videos)
    var planned = Feed.plannedLaunch("a", at: bed.fixture.clock.addingTimeInterval(86000))
    XCTAssertNil(bed.countdown.picture, "a picture with no rocket known")

    planned["rocket"] = "falcon-9"
    bed.fixture.publish(videos, launches: [planned] + past)
    await bed.fixture.refreshCatalog()
    XCTAssertEqual(bed.countdown.picture?.id, "newer")
    XCTAssertEqual(bed.countdown.picture.flatMap(bed.countdown.pictureLine), "Pictured: Title newer, December 18")

    let own = video("a", daysAgo: -1, state: "upcoming")
    bed.fixture.publish([own] + videos.dropFirst(), launches: [planned] + past)
    await bed.fixture.refreshCatalog()
    XCTAssertEqual(bed.countdown.picture?.id, "newer", "a newer list changed the picture")

    var turns: [String?] = []
    for _ in 0 ..< 3 {
      await bed.fixture.pass(CountdownModel.pictureSeconds)
      turns.append(bed.countdown.picture?.id)
    }
    XCTAssertEqual(turns, ["older", "a", "newer"])

    bed.fixture.publish([own], launches: [planned] + past)
    await bed.fixture.refreshCatalog()
    XCTAssertEqual(bed.countdown.picture?.id, "a", "a picture that left the list stayed")
    XCTAssertNil(bed.countdown.picture.flatMap(bed.countdown.pictureLine))
  }

  /// A page of launch "a" with its own white picture, then "b" and "c", each with the picture at its address.
  private func openPage(b: String, c: String) async throws -> (bed: Bed, window: UIWindow) {
    func pictured(_ id: String, _ url: String, state: String = "ended", daysAgo: Double) -> [String: Any] {
      Feed.video(id, state: state, minutesAgo: daysAgo * 1440, launchID: id).merging(["images": ["wide": url]]) { $1 }
    }
    let videos = try [pictured("a", saved(.white), state: "upcoming", daysAgo: -1), pictured("b", b, daysAgo: 1), pictured("c", c, daysAgo: 2)]
    let bed = try await open([("a", 86000)], videos: videos)
    let planned = Feed.plannedLaunch("a", at: bed.fixture.clock.addingTimeInterval(86000)).merging(["rocket": "falcon-9"]) { $1 }
    bed.fixture.publish(videos, launches: [planned] + ["b", "c"].map { ["id": $0, "title": $0, "rocket": "falcon-9"] })
    await bed.fixture.refreshCatalog()
    let window = try show(Page(countdown: bed.countdown))
    try await waitForTheFade()
    XCTAssertGreaterThan(try light(in: window), 0.7, "its own picture did not show")
    XCTAssertNil(bed.countdown.shownLine)
    return (bed, window)
  }

  func testThePictureAndItsLineChangeTogether() async throws {
    let (bed, window) = try await openPage(b: saved(.gray), c: saved(.black))

    await bed.fixture.pass(CountdownModel.pictureSeconds)
    try await waitForTheFade()

    XCTAssertTrue(try (0.3 ..< 0.7).contains(light(in: window)), "the picture did not change")
    XCTAssertEqual(bed.countdown.shownLine?.hasPrefix("Pictured: Title b, "), true, bed.countdown.shownLine ?? "no line")
  }

  func testAPictureThatFailsToLoadLeavesTheOneOnScreenAndItsLineUntilTheNextChange() async throws {
    let (bed, window) = try await openPage(b: "\(Feed.root)/missing.png", c: saved(.gray))

    await bed.fixture.pass(CountdownModel.pictureSeconds)
    try await waitForTheFade()
    XCTAssertEqual(bed.countdown.picture?.id, "b")
    XCTAssertGreaterThan(try light(in: window), 0.7, "the picture on screen left")
    XCTAssertNil(bed.countdown.shownLine, "a picture was named that is not on screen")

    await bed.fixture.pass(CountdownModel.pictureSeconds)
    try await waitForTheFade()
    XCTAssertEqual(bed.countdown.shownPicture?.id, "c", "the pictures stopped at the one that failed")
  }

  func testAPictureOnScreenThatLeavesTheListGivesWayToTheOneAfterTheFailedOne() async throws {
    let missing = "\(Feed.root)/missing.png"
    let c = try saved(.gray)
    let (bed, _) = try await openPage(b: missing, c: c)
    await bed.fixture.pass(CountdownModel.pictureSeconds)
    try await waitForTheFade()
    XCTAssertEqual(bed.countdown.shownPicture?.id, "a")

    let planned = Feed.plannedLaunch("a", at: bed.fixture.clock.addingTimeInterval(80000)).merging(["rocket": "falcon-9"]) { $1 }
    let videos = [("b", missing, 1.0), ("c", c, 2.0)].map { id, url, daysAgo in
      Feed.video(id, state: "ended", minutesAgo: daysAgo * 1440, launchID: id).merging(["images": ["wide": url]]) { $1 }
    }
    bed.fixture.publish(videos, launches: [planned] + ["b", "c"].map { ["id": $0, "title": $0, "rocket": "falcon-9"] })
    await bed.fixture.refreshCatalog()
    try await waitForTheFade()
    XCTAssertEqual(bed.countdown.shownPicture?.id, "c")
  }

  func testALonePictureThatFailsToLoadIsTriedAgainAtTheNextChange() async throws {
    let address = "\(Feed.root)/\(UUID().uuidString).png"
    var own = Feed.broadcast("show", of: "a", state: "upcoming")
    own["images"] = ["wide": address]
    let bed = try await open([("a", 86000)], videos: [own])
    _ = try show(Page(countdown: bed.countdown))
    try await waitForTheFade()
    XCTAssertNil(bed.countdown.shownPicture)

    _ = try saved(.white, at: address)
    await bed.fixture.pass(CountdownModel.pictureSeconds)
    try await waitForTheFade()
    XCTAssertEqual(bed.countdown.shownPicture?.id, "show")
  }
}
