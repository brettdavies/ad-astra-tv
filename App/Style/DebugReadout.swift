#if DEBUG
import SwiftUI

struct DebugReadout: View {
  let identifier: String
  let value: String

  var body: some View {
    Color.clear
      .frame(width: 1, height: 1)
      .accessibilityElement()
      .accessibilityIdentifier(identifier)
      .accessibilityValue(value)
  }
}
#endif
