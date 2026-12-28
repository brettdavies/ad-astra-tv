import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import SwiftUI
import XCTest

extension CountdownModel {
  var shownLine: String? { shownPicture.flatMap(pictureLine) }
}

@MainActor
class CountdownTestCase: ImageStoreTestCase {
  typealias Feed = ManifestFeed

  final class Spoken {
    var words: [String] = []
  }

  struct Bed {
    let fixture: AppFixture
    let countdown: CountdownModel
    let wake: WakeLock
    let spoken: Spoken
  }

  func open(
    _ launches: [(String, Double)], precision: String = "minute", videos: [[String: Any]] = [], on id: String = "a"
  ) async throws -> Bed {
    let fixture = try AppFixture(test: self)
    let entries = launches.map {
      Feed.plannedLaunch($0.0, at: fixture.clock.addingTimeInterval($0.1), precision: precision)
    }
    for (name, seconds) in launches {
      fixture.serveFile(
        name, "scheduled", planned: precision == "day" ? nil : fixture.clock.addingTimeInterval(seconds)
      )
    }
    let ok = await fixture.openWith(videos, launches: entries)
    XCTAssertTrue(ok)
    fixture.model.handle(.countdown(launchID: id))
    fixture.model.viewerActed = false
    let spoken = Spoken()
    let wake = WakeLock()
    let countdown = CountdownModel(
      launchID: id, model: fixture.model, holdsTimers: { false }, announce: { spoken.words.append($0) },
      wakeLock: wake
    )
    countdown.start()
    addTeardownBlock { @MainActor in countdown.stop() }
    await fixture.pass(2)
    return Bed(fixture: fixture, countdown: countdown, wake: wake, spoken: spoken)
  }

  struct Page: View {
    @Bindable var countdown: CountdownModel

    var body: some View {
      CountdownPicture(
        picture: countdown.turns.picture, turn: countdown.turns.number, shown: $countdown.shownPicture,
        onFailure: countdown.loadFailed
      )
    }
  }

  func show(_ view: some View) throws -> UIWindow {
    let window = try UIWindow(windowScene: XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene))
    window.rootViewController = UIHostingController(rootView: view)
    window.isHidden = false
    addTeardownBlock { @MainActor in window.isHidden = true }
    return window
  }

  /// The address of a picture that loads without a server.
  func saved(_ color: UIColor, at address: String = "\(Feed.root)/\(UUID().uuidString).png") throws -> String {
    let url = try XCTUnwrap(URL(string: address))
    let response = try XCTUnwrap(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: ["Cache-Control": "max-age=86400"]))
    ImageStore.shared.cache.storeCachedResponse(CachedURLResponse(response: response, data: png(color)), for: URLRequest(url: url))
    return url.absoluteString
  }

  /// Lets a picture's turn end. The last seconds pass one by one, because a long step can end between two ticks.
  func passATurn(in bed: Bed) async {
    await bed.fixture.pass(CountdownTurns.seconds)
    await bed.fixture.pass(2)
  }

  /// Longer than a fade.
  func waitForTheFade() async throws { try await Task.sleep(for: .milliseconds(1500)) }
}
