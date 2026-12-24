struct GalleryCard: Identifiable {
  let focus: GalleryFocus
  let icon: String
  let name: String
  let line: String
  let action: AppRequest

  var id: GalleryFocus { focus }
  var identifier: String { String(describing: focus) }
  var spoken: String { "\(name), \(line.prefix(1).lowercased())\(line.dropFirst())" }
}

enum GalleryCards {
  private static let all = [
    GalleryCard(
      focus: .allVideos, icon: "square.grid.2x2", name: "All Videos", line: "By rocket, landing site, and year",
      action: .allVideos
    ),
  ]

  static func shown(hasStills: Bool, isDimmed: Bool) -> [GalleryCard] {
    hasStills && !isDimmed ? all : []
  }
}
