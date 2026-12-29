import AdAstraCore
import UIKit

@MainActor
final class MultiviewButton: PlayerFeature {
  static let title = "Multiview"
  static let addTitle = "Add Video"
  static let addIcon = "plus"
  private static let identifier = "multiviewButton"

  private let context: any PlayerContext
  private var element: (modes: [JoinableMode], item: UIMenuElement)?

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

  private var joinable: [JoinableMode] {
    context.fromMultiview ? [] : JoinableMode.all(for: context.video, in: context.services.catalog.state.catalog)
  }

  private var item: UIMenuElement {
    let modes = joinable
    if let element, element.modes == modes { return element.item }
    let made = modes.isEmpty ? makeAction() : makeMenu(for: modes)
    element = (modes, made)
    return made
  }

  private var image: UIImage? { UIImage(systemName: "rectangle.split.2x1") }

  private func makeAction() -> UIAction {
    UIAction(title: Self.title, image: image, identifier: UIAction.Identifier(Self.identifier)) { [weak self] _ in
      self?.openMultiview()
    }
  }

  private func makeMenu(for modes: [JoinableMode]) -> UIMenu {
    let add = UIAction(title: Self.addTitle, image: UIImage(systemName: Self.addIcon)) { [weak self] _ in self?.openMultiview() }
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

  private func open(_ mode: JoinableMode) {
    guard let catalog = context.services.catalog.state.catalog,
          let request = mode.request(for: context.video, in: catalog) else { return }
    context.request(request)
  }
}
