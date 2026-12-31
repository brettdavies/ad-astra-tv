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

/// The lines of a page whose grid has a Year menu over it.
protocol YearGridSituation {
  static var still: Self { get }
  static var stillBelow: Self { get }
  static var stillBelowWithoutYearMenu: Self { get }
  static var control: Self { get }
}

extension BrowseSituation: YearGridSituation {}
extension TogetherSituation: YearGridSituation {}

extension YearGridSituation {
  /// A dimmed still can't play and its menus are off, so it counts as a control and Back leaves.
  init(_ focused: String?, in groups: [MonthGroup], columns: Int, hasYearMenu: Bool, isDimmed: Bool) {
    self = switch StillPlace(isDimmed ? nil : focused, in: groups, columns: columns) {
    case nil: .control
    case .firstRow: .still
    case .below: hasYearMenu ? .stillBelow : .stillBelowWithoutYearMenu
    }
  }
}
