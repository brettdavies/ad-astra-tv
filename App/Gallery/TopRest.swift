import SwiftUI

/// At the largest text a tall still of the first row scrolls the page name off the screen, so a page of stills comes
/// back to rest at its top.
struct TopRest {
  /// Focus is on such a still.
  private(set) var holds = false
  /// Once for each move of focus, so that a return that falls short is not tried forever.
  private var isSpent = false

  mutating func focusMoved(toTallFirstRow: Bool) {
    holds = toTallFirstRow
    isSpent = false
  }

  mutating func takesReturn(from geometry: ScrollGeometry) -> Bool {
    guard holds, !isSpent, geometry.contentOffset.y + geometry.contentInsets.top >= 1 else { return false }
    isSpent = true
    return true
  }
}

extension View {
  /// For the scroll view that holds the stills.
  func restsAtTheTop(_ rest: Binding<TopRest>, on headerID: String, position: Binding<ScrollPosition>) -> some View {
    onScrollPhaseChange { _, phase, context in
      guard phase == .idle, rest.wrappedValue.takesReturn(from: context.geometry) else { return }
      withAnimation(NoticeCover.ease) { position.wrappedValue.scrollTo(id: headerID, anchor: .top) }
    }
  }
}
