import AdAstraCore
import UIKit

@MainActor
final class WatchTogetherButton: PlayerFeature {
  enum Mode: CaseIterable {
    case launchTogether

    var title: String {
      switch self {
      case .launchTogether: "Launch Together"
      }
    }

    var symbol: String {
      switch self {
      case .launchTogether: GalleryCards.launchTogetherIcon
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

  /// None in Multiview's full screen, and none for a video that Launch Together can't take.
  var joinable: [Mode] {
    guard !context.fromMultiview, let catalog = context.services.catalog.state.catalog else { return [] }
    return Mode.allCases.filter { joins($0, in: catalog) }
  }

  private func joins(_ mode: Mode, in catalog: Catalog) -> Bool {
    switch mode {
    case .launchTogether:
      TogetherPair.canStart(context.video, launch: catalog.launches.first { $0.id == context.video.launchID })
    }
  }

  private func makeMenu(for modes: [Mode]) -> UIMenu {
    let actions = modes.map { mode in
      UIAction(title: mode.title, image: UIImage(systemName: mode.symbol)) { [weak self] _ in self?.open(mode) }
    }
    return UIMenu(
      title: Self.menuTitle, image: UIImage(systemName: GalleryCards.launchTogetherIcon),
      identifier: UIMenu.Identifier("watchTogetherButton"), children: actions
    )
  }

  private func open(_ mode: Mode) {
    switch mode {
    case .launchTogether: context.request(.launchTogetherWith(context.video))
    }
  }
}
