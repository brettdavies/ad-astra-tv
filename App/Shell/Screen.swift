import AdAstraCore

enum Origin: Equatable {
  case gallery, allVideos, launchTogether, multiview, search, countdown(String), leftOpen
  indirect case mission(MissionPlace)
}

/// A page over the Gallery. Two of the same kind are two pages.
struct Page: Hashable {
  let number: Int
  let screen: Screen

  static func == (one: Page, other: Page) -> Bool { one.number == other.number }

  func hash(into hasher: inout Hasher) { hasher.combine(number) }
}

enum Screen {
  case opening
  case trouble
  case gallery(focus: GalleryFocus?)
  case player(PlayerModel, origin: Origin)
  case multiview(MultiviewStart)
  case countdown(launchID: String)
  /// `readingAt` is how far down the row's page was scrolled. Without it the page is not open.
  case settings(focus: SettingsRow?, readingAt: Double? = nil)
  case allVideos(focus: String?)
  case launchTogether
  case search(focus: String?)
  case mission(MissionPlace)

  var isTrouble: Bool {
    if case .trouble = self { true } else { false }
  }

  /// The opening, the trouble page, and the Gallery lie under every page.
  var isBase: Bool {
    switch self {
    case .opening, .trouble, .gallery: true
    default: false
    }
  }

  var endsSearch: Bool {
    switch self {
    case .gallery, .allVideos: true
    default: false
    }
  }

  var name: String {
    switch self {
    case .opening: "opening"
    case .trouble: "trouble"
    case .gallery: "gallery"
    case .player: "player"
    case .multiview: "multiview"
    case .countdown: "countdown"
    case .settings: "settings"
    case .allVideos: "allVideos"
    case .launchTogether: "launchTogether"
    case .search: "search"
    case .mission: "mission"
    }
  }
}

extension CatalogState {
  var catalog: Catalog? {
    switch self {
    case let .ready(catalog, _): catalog
    case let .noConnection(saved): saved
    case .waiting, .unavailable: nil
    }
  }
}
