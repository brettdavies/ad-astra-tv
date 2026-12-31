import AdAstraCore
import AVFoundation
import Foundation

/// Serves a recording's playlists with steady dates. Only the playlists come through here; the video loads straight
/// from the host.
final class SteadyLoader: NSObject, AVAssetResourceLoaderDelegate, @unchecked Sendable {
  /// The system asks a delegate only for schemes it cannot load itself.
  private static let schemes = ["https": "steadys", "http": "steady"]

  let fixedPoint: FixedPoint
  private let allows: @Sendable (_ asked: URL, _ answered: URL) -> Bool
  private let session: URLSession
  private let queue = DispatchQueue(label: "steady-loader")
  private let lock = NSLock()
  private var playlist: SteadyPlaylist?
  private var isCancelled = false
  private var hasRefused = false

  init(fixedPoint: FixedPoint, allows: @escaping @Sendable (_ asked: URL, _ answered: URL) -> Bool) {
    self.fixedPoint = fixedPoint
    self.allows = allows
    let setup = URLSessionConfiguration.ephemeral
    setup.urlCache = nil
    session = URLSession(configuration: setup)
  }

  /// Where the shared clock's 0 is in the video, once a media playlist has been read.
  var clockZero: Double? { lock.withLock { playlist.map { $0.fixedPlace - fixedPoint.clock } } }

  /// A playlist came from a host that is not allowed.
  var isRefused: Bool { lock.withLock { hasRefused } }

  func date(at place: Double) -> Date? { lock.withLock { playlist }?.date(at: place) }

  func asset(for url: URL) -> AVURLAsset {
    var parts = URLComponents(url: url, resolvingAgainstBaseURL: false)
    parts?.scheme = url.scheme.flatMap { Self.schemes[$0] } ?? url.scheme
    let asset = AVURLAsset(url: parts?.url ?? url)
    asset.resourceLoader.setDelegate(self, queue: queue)
    return asset
  }

  /// The address with the scheme the host knows.
  static func real(_ url: URL) -> URL {
    guard let scheme = schemes.first(where: { $0.value == url.scheme })?.key,
          var parts = URLComponents(url: url, resolvingAgainstBaseURL: false)
    else { return url }
    parts.scheme = scheme
    return parts.url ?? url
  }

  func cancel() {
    queue.async {
      self.isCancelled = true
      self.session.invalidateAndCancel()
    }
  }

  func resourceLoader(
    _: AVAssetResourceLoader, shouldWaitForLoadingOfRequestedResource request: AVAssetResourceLoadingRequest
  ) -> Bool {
    // A task made on an invalidated session raises an exception.
    guard !isCancelled, let url = request.request.url else { return false }
    let asked = Self.real(url)
    session.dataTask(with: asked) { [self] data, response, error in
      // Two qualities' lists are asked for together, each is slow to rewrite, and the session answers one at a time.
      DispatchQueue.global(qos: .userInitiated).async { [self] in
        if let answered = response?.url, !allows(asked, answered) {
          lock.withLock { hasRefused = true }
          return request.finishLoading(with: URLError(.badServerResponse))
        }
        guard let data, let response = response as? HTTPURLResponse, response.statusCode == 200,
              let answered = response.url,
              let original = String(bytes: data, encoding: .utf8), let text = served(original, from: answered)
        else { return request.finishLoading(with: error ?? URLError(.badServerResponse)) }
        let body = Data(text.utf8)
        request.contentInformationRequest?.contentType = "public.m3u-playlist"
        request.contentInformationRequest?.contentLength = Int64(body.count)
        request.dataRequest?.respond(with: body)
        request.finishLoading()
      }
    }.resume()
    return true
  }

  /// A master playlist goes through unchanged; nil when a media playlist has no dates that lead to the fixed point.
  private func served(_ text: String, from base: URL) -> String? {
    guard text.contains("#EXTINF") else { return text }
    guard var steady = SteadyPlaylist(text, fixedPoint: fixedPoint, base: base) else { return nil }
    let answer = steady.text
    steady.text = "" // only places and dates are needed once it is answered
    lock.withLock { playlist = steady }
    return answer
  }
}
