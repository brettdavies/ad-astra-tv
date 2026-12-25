#if DEBUG
import SwiftUI

struct PositionReadout: View {
  let model: PlayerModel
  @State private var seconds = 0.0

  var body: some View {
    DebugReadout(identifier: "playerPosition", value: String(format: "%.1f", seconds))
      .task {
        while !Task.isCancelled {
          seconds = model.player.position
          try? await Task.sleep(for: .milliseconds(250))
        }
      }
  }
}
#endif
