import AdAstraCore

/// A page over the Gallery. Two of the same kind are two pages.
struct Page: Hashable {
  let number: Int
  let screen: Screen
  /// The app or a notice started this video, so Back leads to the place the viewer had and not to the video.
  var keepsPlace = false

  static func == (one: Page, other: Page) -> Bool { one.number == other.number }

  func hash(into hasher: inout Hasher) { hasher.combine(number) }
}

enum Screen {
  case opening
  case trouble
  case gallery
  case player(PlayerModel)
  /// A video under another page. Its player is closed, and Back opens it again at its place.
  case coveredVideo(PlayerReturn)
  case multiview(MultiviewStart)
  /// The pictures under another page, which Back opens again at their places.
  case coveredPictures(Pictures)
  case countdown(launchID: String)
  case settings
  case settingsPage(SettingsPage)
  case allVideos
  case launchTogether(TogetherModel)
  case search
  case mission(Video)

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

  var isSearch: Bool {
    if case .search = self { true } else { false }
  }

  var isMultiview: Bool {
    if case .multiview = self { true } else { false }
  }

  var isTogetherPage: Bool { together != nil }

  var together: TogetherModel? {
    if case let .launchTogether(model) = self { model } else { nil }
  }

  var name: String {
    switch self {
    case .opening: "opening"
    case .trouble: "trouble"
    case .gallery: "gallery"
    case .player, .coveredVideo: "player"
    case .multiview, .coveredPictures: "multiview"
    case .countdown: "countdown"
    case .settings: "settings"
    case .settingsPage: "settingsPage"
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
