import AdAstraCore
import UIKit

@MainActor
final class WatchTogetherButton: PlayerFeature {
  enum Mode: CaseIterable {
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
  }

  static let menuTitle = "Watch Together"

  private let context: any PlayerContext
  private var offered: [Mode] = []
  private var menu: UIMenu?

  var chrome: PlayerChrome {
    var chrome = PlayerChrome()
    let modes = joinable
    if modes != offered {
      offered = modes
      menu = modes.isEmpty ? nil : makeMenu(for: modes)
    }
    if let menu { chrome.menuItems = [menu] }
    return chrome
  }

  init(context: any PlayerContext) {
    self.context = context
  }

  func handle(_ signal: PlayerSignal) {}

  func close() {}

  var joinable: [Mode] {
    guard !context.fromMultiview, let catalog = context.services.catalog.state.catalog else { return [] }
    return Mode.allCases.filter { joins($0, in: catalog) }
  }

  private func joins(_ mode: Mode, in catalog: Catalog) -> Bool {
    switch mode {
    case .launchTogether: TogetherPair.canStart(context.video, launch: launch(in: catalog))
    case .landTogether: landKind(in: catalog) != nil
    }
  }

  private func launch(in catalog: Catalog) -> LaunchEntry? {
    catalog.launches.first { $0.id == context.video.launchID }
  }

  /// Boosters when this launch's landing of one counts, otherwise ships.
  private func landKind(in catalog: Catalog) -> LandingKind? {
    guard let launch = launch(in: catalog), TogetherPair.canStart(context.video, launch: launch) else { return nil }
    return LandingKind.allCases.first { LandingRules.offers(launch, kind: $0) }
  }

  private func makeMenu(for modes: [Mode]) -> UIMenu {
    let actions = modes.map { mode in
      UIAction(title: mode.title, image: UIImage(named: mode.icon)) { [weak self] _ in self?.open(mode) }
    }
    return UIMenu(
      title: Self.menuTitle, image: UIImage(named: GalleryCards.launchTogetherIcon),
      identifier: UIMenu.Identifier("watchTogetherButton"), children: actions
    )
  }

  private func open(_ mode: Mode) {
    switch mode {
    case .launchTogether: context.request(.launchTogetherWith(context.video))
    case .landTogether:
      guard let catalog = context.services.catalog.state.catalog, let kind = landKind(in: catalog) else { return }
      context.request(.landTogetherWith(context.video, kind))
    }
  }
}
