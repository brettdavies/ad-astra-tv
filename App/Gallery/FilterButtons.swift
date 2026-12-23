import AdAstraCore
import SwiftUI

struct FilterButtons: View {
  @Binding var filters: VideoFilters

  var body: some View {
    FilterToggle(title: "Broadcasts", isOn: $filters.showsBroadcasts)
    FilterToggle(title: "Videos", isOn: $filters.showsVideos)
  }
}

private struct FilterToggle: View {
  let title: String
  @Binding var isOn: Bool

  var body: some View {
    Button {
      isOn.toggle()
    } label: {
      HStack(spacing: 14) {
        Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
        Text(title)
      }
    }
    .buttonStyle(.capsuleGlass)
    .accessibilityLabel(title)
    .accessibilityIdentifier("filter\(title)")
    .accessibilityValue(isOn ? "on" : "off")
    .accessibilityAddTraits(.isToggle)
  }
}
