import SwiftUI

/// The listeners that hear a press outside a page's own line. Each takes the model it tells, so no page can hand one a
/// handler of its own.
extension View {
  /// Answers a Back that the page on screen left alone. It goes on the page and not on the stack: there it would come
  /// before a page's own answer and before the player's bar.
  func pageBack(_ model: AppModel) -> some View {
    modifier(PageBack(model: model))
  }

  /// Answers a Back that reaches no view.
  func unheardBack(_ model: AppModel) -> some View {
    background(WindowBack(action: model.path.isEmpty ? nil : { model.backPressed() }))
  }

  func notesPresses(in model: AppModel) -> some View {
    background(PressObserver(countsFocusMoves: true) { model.pressed() })
  }

  func notesPresses(in multiview: MultiviewModel) -> some View {
    background(PressObserver { multiview.viewerActed() })
  }

  func playerButtons(_ model: PlayerModel) -> some View {
    background(PressObserver(pressTypes: [.select]) { model.selectPressed() })
      .background(PressObserver(pressTypes: [.downArrow, .upArrow]) { model.closeOffer() })
      .background(PressObserver(pressTypes: [.menu]) { model.backSeen() })
      .remotePlayPause(model.playPauseSituation) { act in
        switch act {
        case .closesOffer: model.closeOffer()
        case .togglesIfSystemDoesNot: model.playPausePressed()
        }
      }
  }
}

private struct PageBack: ViewModifier {
  let model: AppModel

  func body(content: Content) -> some View {
    content.onExitCommand(perform: model.leavesBackToTheSystem ? nil : { model.backPressed() })
  }
}
