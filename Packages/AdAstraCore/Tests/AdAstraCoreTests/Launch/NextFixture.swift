@testable import AdAstraCore
import Foundation

enum NextFixture {
  static let now = Fixture.date("2026-12-23T18:00:00Z")

  static func calendar(_ zone: String = "America/Chicago") -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: zone)!
    calendar.locale = Locale(identifier: "en_US")
    return calendar
  }

  static func entry(
    _ id: String, ahead seconds: Double?, precision: PlannedPrecision = .minute, from now: Date = NextFixture.now
  ) -> LaunchEntry {
    LaunchEntry(
      id: id, title: "Title \(id)", plannedLiftoffAt: seconds.map { now.addingTimeInterval($0) },
      plannedPrecision: seconds == nil ? nil : precision
    )
  }

  static func catalog(_ entries: [LaunchEntry], age: Double = 30, at now: Date = NextFixture.now) -> Catalog {
    Catalog(generatedAt: now.addingTimeInterval(-age), refreshSeconds: 60, videos: [], launches: entries)
  }

  static func scheduled(
    _ id: String = "a", ahead seconds: Double, generatedAge: Double = 2, checkedAge: Double = 2, at now: Date = NextFixture.now
  ) -> LaunchFile {
    LaunchFile(
      id: id, generatedAt: now.addingTimeInterval(-generatedAge), status: .scheduled,
      plannedLiftoffAt: now.addingTimeInterval(seconds), plannedPrecision: .minute,
      clockCheckedAt: now.addingTimeInterval(-checkedAge)
    )
  }

  static func tracking(_ entries: [LaunchEntry], file: LaunchFile? = nil, age: Double = 30) -> NextLaunch {
    var next = NextLaunch()
    next.update(catalog: catalog(entries, age: age), file: file, now: now, calendar: NextFixture.calendar())
    return next
  }
}
