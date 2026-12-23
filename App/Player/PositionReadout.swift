#if DEBUG
import AVFoundation
import SwiftUI

struct PositionReadout: View {
  let player: AVPlayer
  @State private var seconds = 0.0

  var body: some View {
    Color.clear
      .frame(width: 1, height: 1)
      .accessibilityElement()
      .accessibilityIdentifier("playerPosition")
      .accessibilityValue(String(format: "%.1f", seconds))
      .task {
        while !Task.isCancelled {
          seconds = player.currentTime().seconds
          try? await Task.sleep(for: .milliseconds(250))
        }
      }
  }
}
#endif
