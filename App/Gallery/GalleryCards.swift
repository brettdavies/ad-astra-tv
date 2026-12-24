struct GalleryCard: Identifiable {
  let focus: GalleryFocus
  let icon: String
  let name: String
  let line: String
  let action: AppRequest
  /// True when `icon` names a drawing in the asset catalog rather than an SF Symbol.
  var isDrawing = false

  var id: GalleryFocus { focus }
  var identifier: String { String(describing: focus) }
  var spoken: String { "\(name), \(line.prefix(1).lowercased())\(line.dropFirst())" }
}

enum GalleryCards {
  static let launchTogetherIcon = "LaunchTogether"
  static let landTogetherIcon = "LandTogether"

  private static let launchTogether = GalleryCard(
    focus: .launchTogether, icon: launchTogetherIcon, name: "Launch Together",
    line: "2 to 4 launches, lifting off at once", action: .launchTogether, isDrawing: true
  )

  private static let landTogether = GalleryCard(
    focus: .landTogether, icon: landTogetherIcon, name: "Land Together",
    line: "2 to 4 launches, landing at once", action: .landTogether, isDrawing: true
  )

  private static let allVideos = GalleryCard(
    focus: .allVideos, icon: "square.grid.2x2", name: "All Videos", line: "By rocket, landing site, and year",
    action: .allVideos
  )

  static func shown(hasStills: Bool, isDimmed: Bool, offersTogether: Bool, offersLanding: Bool = false) -> [GalleryCard] {
    guard hasStills, !isDimmed else { return [] }
    return (offersTogether ? [launchTogether] : []) + (offersLanding ? [landTogether] : []) + [allVideos]
  }
}
