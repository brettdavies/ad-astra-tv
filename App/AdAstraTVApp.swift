import SwiftUI

@main
struct AdAstraTVApp: App {
  var body: some Scene {
    WindowGroup {
      root.assistiveSettings()
    }
  }

  @ViewBuilder private var root: some View {
    #if DEBUG
    if StylePreview.isRequested {
      StylePreview()
    } else {
      PlayerScreen()
    }
    #else
    PlayerScreen()
    #endif
  }
}
