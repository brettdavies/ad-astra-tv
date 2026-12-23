import UIKit

@MainActor
final class MultiviewButton: PlayerFeature {
  private let context: any PlayerContext

  private lazy var action: UIAction = .init(
    title: "Multiview", image: UIImage(systemName: "rectangle.split.2x2"),
    identifier: UIAction.Identifier("multiviewButton")
  ) { [weak self] _ in self?.open() }

  var chrome: PlayerChrome {
    var chrome = PlayerChrome()
    if !context.fromMultiview { chrome.menuItems = [action] }
    return chrome
  }

  init(context: any PlayerContext) {
    self.context = context
  }

  func handle(_ signal: PlayerSignal) {}

  func close() {}

  private func open() {
    context.request(.multiview(.with(context.video)))
  }
}
