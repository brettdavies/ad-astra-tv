import Foundation

public struct ShelfSection: Sendable, Equatable {
  public let title: String
  public let items: [ShelfItem]

  /// Neighbouring items with the same section title, in order. A title that comes back later starts a new section.
  public static func grouping(_ items: [ShelfItem]) -> [ShelfSection] {
    var sections: [ShelfSection] = []
    for item in items {
      if let last = sections.last, last.title == item.section {
        sections[sections.count - 1] = ShelfSection(title: last.title, items: last.items + [item])
      } else {
        sections.append(ShelfSection(title: item.section, items: [item]))
      }
    }
    return sections
  }
}
