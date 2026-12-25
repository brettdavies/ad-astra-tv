import AdAstraCore
import UIKit

@MainActor
final class MultiviewButton: PlayerFeature {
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

  static let title = "Multiview"
  static let addTitle = "Add a Video"
  private static let identifier = "multiviewButton"

  private let context: any PlayerContext
  private var element: (modes: [Mode], item: UIMenuElement)?

  var chrome: PlayerChrome {
    var chrome = PlayerChrome()
    if !context.fromMultiview { chrome.menuItems = [item] }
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

  private var item: UIMenuElement {
    let modes = joinable
    if let element, element.modes == modes { return element.item }
    let made = modes.isEmpty ? makeAction() : makeMenu(for: modes)
    element = (modes, made)
    return made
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

  private var image: UIImage? { UIImage(systemName: "rectangle.split.2x1") }

  private func makeAction() -> UIAction {
    UIAction(title: Self.title, image: image, identifier: UIAction.Identifier(Self.identifier)) { [weak self] _ in
      self?.openMultiview()
    }
  }

  private func makeMenu(for modes: [Mode]) -> UIMenu {
    let add = UIAction(title: Self.addTitle, image: UIImage(systemName: "plus")) { [weak self] _ in self?.openMultiview() }
    let together = modes.map { mode in
      UIAction(title: mode.title, image: UIImage(named: mode.icon)) { [weak self] _ in self?.open(mode) }
    }
    return UIMenu(
      title: Self.title, image: image, identifier: UIMenu.Identifier(Self.identifier), children: [add] + together
    )
  }

  private func openMultiview() {
    context.request(.multiview(.with(context.video)))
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
