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
}
