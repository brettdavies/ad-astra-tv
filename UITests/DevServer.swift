import XCTest

enum DevServer {
  private final class BundleMarker {}

  /// Only the development server is plain http; any https address is a real host that must not get test commands or reads.
  private static func catalogAddress() throws -> URL {
    let value = Bundle(for: BundleMarker.self).object(forInfoDictionaryKey: "CATALOG_URL") as? String ?? ""
    guard let catalog = URL(string: value), catalog.scheme == "http", catalog.host != nil else {
      throw XCTSkip("Build with CATALOG_URL set to the development server's plain http catalog address.")
    }
    return catalog
  }

  static func control(_ body: [String: Any]) async throws {
    guard var parts = try URLComponents(url: catalogAddress(), resolvingAgainstBaseURL: false) else {
      throw XCTSkip("The catalog address is not a URL.")
    }
    parts.path = "/control"
    parts.query = nil
    var request = try URLRequest(url: XCTUnwrap(parts.url))
    request.httpMethod = "POST"
    request.httpBody = try JSONSerialization.data(withJSONObject: body)
    let (_, response) = try await URLSession.shared.data(for: request)
    XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200, "the server refused \(body)")
  }

  static func manifest() async throws -> [String: Any] {
    let (data, response) = try await URLSession.shared.data(from: catalogAddress())
    XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200, "the server did not give the manifest")
    return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
  }
}
