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
  static let launchTogetherIcon = "arrow.up.to.line"

  private static let launchTogether = GalleryCard(
    focus: .launchTogether, icon: launchTogetherIcon, name: "Launch Together",
    line: "2 to 4 launches, lifting off at once", action: .launchTogether
  )

  private static let allVideos = GalleryCard(
    focus: .allVideos, icon: "square.grid.2x2", name: "All Videos", line: "By rocket, landing site, and year",
    action: .allVideos
  )

  static func shown(hasStills: Bool, isDimmed: Bool, offersTogether: Bool) -> [GalleryCard] {
    guard hasStills, !isDimmed else { return [] }
    return offersTogether ? [launchTogether, allVideos] : [allVideos]
  }
}
