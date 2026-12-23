import Foundation

public struct MonthGroup: Sendable, Equatable, Identifiable {
  public let id: String
  public let title: String
  public let isLive: Bool
  public let videos: [Video]
}

public enum MonthGroups {
  public static let liveID = "live"

  /// `videos` arrive in `VideoList` order. Live ones form one group first and never join a month.
  public static func groups(from videos: [Video], calendar: Calendar) -> [MonthGroup] {
    var result: [MonthGroup] = []
    let live = videos.filter(\.isLive)
    if !live.isEmpty { result.append(MonthGroup(id: liveID, title: "Live", isLive: true, videos: live)) }
    var months: [String: [Video]] = [:]
    var order: [(id: String, date: Date)] = []
    for video in videos where !video.isLive {
      let id = monthID(of: video.date, calendar: calendar)
      if months[id] == nil { order.append((id, video.date)) }
      months[id, default: []].append(video)
    }
    for (id, date) in order {
      result.append(
        MonthGroup(id: id, title: title(of: date, calendar: calendar), isLive: false, videos: months[id] ?? [])
      )
    }
    return result
  }

  private static func monthID(of date: Date, calendar: Calendar) -> String {
    let parts = calendar.dateComponents([.year, .month], from: date)
    return String(format: "%04d-%02d", parts.year ?? 0, parts.month ?? 0)
  }

  private static func title(of date: Date, calendar: Calendar) -> String {
    date.formatted(
      Date.FormatStyle(
        locale: calendar.locale ?? Locale(identifier: "en_US"), calendar: calendar, timeZone: calendar.timeZone
      )
      .month(.wide).year()
    )
  }
}
