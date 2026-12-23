@testable import AdAstraCore
import Foundation

enum MultiviewFixture {
  static let now = Date(timeIntervalSince1970: 1_800_000_000)

  static func video(_ id: String, minutesAgo: Double = 0, live: Bool = true) -> Video {
    Video(
      id: id, kind: .broadcast, title: id, description: "",
      date: now.addingTimeInterval(-minutesAgo * 60),
      state: live ? .live : .ended,
      streamURL: URL(string: "https://example.com/\(id).m3u8")
    )
  }

  static func live(_ count: Int) -> [Video] {
    (1 ... count).map { video("v\($0)", minutesAgo: Double($0)) }
  }
}
