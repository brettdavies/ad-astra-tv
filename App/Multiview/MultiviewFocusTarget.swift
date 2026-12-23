import SwiftUI

extension View {
  /// Takes focus the moment the view exists when it was asked for before that.
  func multiviewFocus(
    _ id: MultiviewFocus, _ focus: FocusState<MultiviewFocus?>.Binding, pending: Binding<MultiviewFocus?>
  ) -> some View {
    focused(focus, equals: id)
      .onAppear {
        guard pending.wrappedValue == id else { return }
        focus.wrappedValue = id
        pending.wrappedValue = nil
      }
  }
}
