import XCTest

enum DevServer {
  private final class BundleMarker {}

  static func control(_ body: [String: Any]) async throws {
    let value = Bundle(for: BundleMarker.self).object(forInfoDictionaryKey: "CATALOG_URL") as? String ?? ""
    // Only the development server is plain http; any https address is a real host that must not get test commands.
    guard let catalog = URL(string: value), catalog.scheme == "http", catalog.host != nil,
          var parts = URLComponents(url: catalog, resolvingAgainstBaseURL: false)
    else {
      throw XCTSkip("Build with CATALOG_URL set to the development server's plain http catalog address.")
    }
    parts.path = "/control"
    parts.query = nil
    var request = try URLRequest(url: XCTUnwrap(parts.url))
    request.httpMethod = "POST"
    request.httpBody = try JSONSerialization.data(withJSONObject: body)
    let (_, response) = try await URLSession.shared.data(for: request)
    XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200, "the server refused \(body)")
  }
}
