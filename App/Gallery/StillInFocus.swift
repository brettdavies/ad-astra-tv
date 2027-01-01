import SwiftUI

/// The still that is about to get focus, and the stills that are whole on the screen.
struct StillInFocus {
  var wanted: String?
  var whole: [String] = []
}

extension View {
  /// Brings the wanted still into view and gives it focus. A lazy grid has no still to focus before it is in view.
  func givesFocus(
    to still: Binding<StillInFocus>, position: Binding<ScrollPosition>, focus: FocusState<String?>.Binding
  ) -> some View {
    onScrollTargetVisibilityChange(idType: String.self, threshold: 1) { still.wrappedValue.whole = $0 }
      .task(id: still.wrappedValue.wanted) {
        guard let id = still.wrappedValue.wanted else { return }
        // The visibility report follows the layout of the changed list.
        try? await Task.sleep(for: .milliseconds(100))
        guard still.wrappedValue.wanted == id else { return }
        if !still.wrappedValue.whole.contains(id) { position.wrappedValue.scrollTo(id: id, anchor: .center) }
        focus.wrappedValue = id
        still.wrappedValue.wanted = nil
      }
  }

  /// With few stills the focus engine can leave the focused one's name and date off the screen.
  func showsWhole(_ focused: String?, among stills: Binding<StillInFocus>, position: Binding<ScrollPosition>) -> some View {
    modifier(ShowsWholeStill(focused: focused, stills: stills, position: position))
  }
}

private struct ShowsWholeStill: ViewModifier {
  let focused: String?
  @Binding var stills: StillInFocus
  @Binding var position: ScrollPosition
  @State private var offset: CGFloat = 0

  private struct Rest: Equatable {
    let still: String?
    let offset: CGFloat
  }

  func body(content: Content) -> some View {
    content
      .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y } action: { offset = $1 }
      // The scroll phase can stay decelerating after a move of focus, so rest is an offset that holds still.
      .task(id: Rest(still: focused, offset: offset)) {
        try? await Task.sleep(for: .milliseconds(100))
        guard !Task.isCancelled, let focused, !stills.whole.contains(focused) else { return }
        withAnimation(NoticeCover.ease) { position.scrollTo(id: focused) }
      }
  }
}
