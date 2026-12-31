import AdAstraCore

/// Where the still in focus stands in a grid.
enum StillPlace: Equatable {
  case firstRow, below

  /// Nil when `focused` is no still of the grid.
  init?(_ focused: String?, in groups: [MonthGroup], columns: Int) {
    guard let focused, let first = groups.first, groups.contains(where: { $0.videos.contains { $0.id == focused } })
    else { return nil }
    self = first.videos.prefix(columns).contains { $0.id == focused } ? .firstRow : .below
  }
}
