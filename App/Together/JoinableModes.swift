import AdAstraCore

/// A mode that a broadcast can join, offered beside Add Video.
enum JoinableMode: CaseIterable {
  case launchTogether, landTogether

  var title: String {
    switch self {
    case .launchTogether: ControlButton.launchTogether.title
    case .landTogether: ControlButton.landTogether.title
    }
  }

  var icon: String {
    switch self {
    case .launchTogether: GalleryCards.launchTogetherIcon
    case .landTogether: GalleryCards.landTogetherIcon
    }
  }

  static func all(for video: Video, in catalog: Catalog?) -> [JoinableMode] {
    guard let catalog else { return [] }
    return allCases.filter { $0.request(for: video, in: catalog) != nil }
  }

  /// Opens the mode's page with this video's launch chosen, or nothing when the launch can't take part.
  func request(for video: Video, in catalog: Catalog) -> AppRequest? {
    let launch = catalog.launches.first { $0.id == video.launchID }
    guard TogetherPair.canStart(video, launch: launch) else { return nil }
    switch self {
    case .launchTogether: return .launchTogetherWith(video)
    case .landTogether: return launch.flatMap(Self.landKind).map { .landTogetherWith(video, $0) }
    }
  }

  /// Boosters when this launch's landing of one counts, otherwise ships.
  private static func landKind(of launch: LaunchEntry) -> LandingKind? {
    LandingKind.allCases.first { LandingRules.offers(launch, kind: $0) }
  }
}
