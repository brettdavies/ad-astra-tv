import SwiftUI

@main
struct AdAstraTVApp: App {
  @State private var model = AppModel.makeLive()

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
      shell
    }
    #else
    shell
    #endif
  }

  @ViewBuilder private var shell: some View {
    if let model {
      RootView(model: model)
    } else {
      TroubleView()
    }
  }
}
