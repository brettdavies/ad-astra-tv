import AdAstraCore
import SwiftUI
import UIKit

final class MomentsTabController: UIHostingController<MomentsView> {
  private let state: MomentsState
  private let choose: (Moment) -> Void
  private let chooseShortVersion: () -> Void
  var opened: () -> Void = {}

  init(state: MomentsState, choose: @escaping (Moment) -> Void, chooseShortVersion: @escaping () -> Void) {
    self.state = state
    self.choose = choose
    self.chooseShortVersion = chooseShortVersion
    super.init(rootView: MomentsView(state: state, choose: choose, chooseShortVersion: chooseShortVersion))
    title = MomentsTab.title
    view.backgroundColor = .clear
    safeAreaRegions = []
    resize(for: AssistiveState.shared.textSize)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) is not supported")
  }

  override func viewWillAppear(_ animated: Bool) {
    super.viewWillAppear(animated)
    opened()
  }

  func resize(for size: DynamicTypeSize) {
    let panel = MomentsLayout.panel(for: size)
    if preferredContentSize != panel { preferredContentSize = panel }
  }

  func selectShortVersion() {
    chooseShortVersion()
  }

  func select(_ id: String) {
    guard let moment = state.moments.first(where: { $0.id == id }) else { return }
    choose(moment)
  }
}
