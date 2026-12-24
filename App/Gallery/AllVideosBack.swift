import AdAstraCore

enum AllVideosBack: Equatable {
  case gallery
  case top

  /// Back from a still below the first row goes to the top, on the Year menu, when that menu is there; anything else leaves.
  static func destination(focused: String?, groups: [MonthGroup], columns: Int, hasYearMenu: Bool) -> AllVideosBack {
    guard hasYearMenu, let focused, let first = groups.first else { return .gallery }
    let inFirstRow = first.videos.prefix(columns).contains { $0.id == focused }
    let isStill = groups.contains { group in group.videos.contains { $0.id == focused } }
    return isStill && !inFirstRow ? .top : .gallery
  }
}
