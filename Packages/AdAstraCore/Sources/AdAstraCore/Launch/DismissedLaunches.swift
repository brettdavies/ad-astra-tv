import Foundation

struct DismissedLaunches: Sendable, Equatable {
  static let keepSeconds: Double = 86400

  private struct Entry: Sendable, Equatable {
    var times: Set<Date>
    var endedAt: Date
    var isReopened = false
  }

  private var entries: [String: Entry] = [:]

  static func isForgotten(_ stamp: Date, now: Date) -> Bool {
    stamp <= now.addingTimeInterval(-keepSeconds)
  }

  func endedAt(_ id: String) -> Date? { entries[id]?.endedAt }

  func blocks(_ id: String, at time: Date) -> Bool {
    entries[id].map { !$0.isReopened && $0.times.contains(time) } ?? false
  }

  mutating func record(_ id: String, times: Set<Date>, endedAt: Date) {
    let old = entries[id]
    entries[id] = Entry(times: (old?.times ?? []).union(times), endedAt: max(old?.endedAt ?? endedAt, endedAt))
  }

  mutating func reopen(for file: LaunchFile) {
    guard !file.isEnding, var entry = entries[file.id], file.generatedAt > entry.endedAt else { return }
    entry.isReopened = true
    entry.times.formUnion([file.plannedLiftoffAt].compactMap(\.self))
    entries[file.id] = entry
  }

  mutating func absorb(_ file: LaunchFile, planned current: Date?) {
    guard file.isEnding, var entry = entries[file.id], file.generatedAt > entry.endedAt else { return }
    entry.endedAt = file.generatedAt
    entry.isReopened = false
    entry.times.formUnion([file.plannedLiftoffAt, current].compactMap(\.self))
    entries[file.id] = entry
  }

  mutating func prune(keeping ids: Set<String>, now: Date) {
    entries = entries.filter { id, entry in
      ids.contains(id) || !Self.isForgotten(entry.endedAt, now: now) || entry.times.contains { !Self.isForgotten($0, now: now) }
    }
  }
}
