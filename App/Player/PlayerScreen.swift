import AdAstraCore
import SwiftUI

struct PlayerScreen: View {
  @State private var source: ModelSource
  @Environment(\.scenePhase) private var scenePhase

  init(model: PlayerModel) {
    _source = State(initialValue: ModelSource { model })
  }

  var body: some View {
    if let model = source.model {
      PlayerContent(model: model)
        .onChange(of: scenePhase) { _, phase in model.scenePhaseChanged(phase) }
    }
  }
}

private struct PlayerContent: View {
  let model: PlayerModel

  var body: some View {
    ZStack {
      if let player = model.player as? StreamPlayer {
        SystemPlayer(
          model: model, player: player, metadata: model.metadata, overlay: model.overlay, coverShown: model.cover != nil
        )
      }
      if let cover = model.cover { cover }
    }
    .ignoresSafeArea()
    .onExitCommand(perform: model.playerHandlesBack ? nil : { model.backPressed() })
    .background(
      BackGuard(
        barShown: { model.transportBarVisible },
        covered: { model.cover != nil },
        fromMultiview: { model.fromMultiview },
        leave: { model.backPressed() }
      )
    )
    .onPlayPauseCommand(perform: model.handlesPlayPause ? { model.playPausePressed() } : nil)
    .onAppear {
      DebugLog.write("screen shown: player")
      model.start()
    }
    .onDisappear { model.close() }
    #if DEBUG
    .onReceive(NotificationCenter.default.publisher(for: UIFocusSystem.didUpdateNotification)) { note in
      let context = note.userInfo?[UIFocusSystem.focusUpdateContextUserInfoKey] as? UIFocusUpdateContext
      DebugLog.write("focus moved to \(context?.nextFocusedItem.map { String(describing: type(of: $0)) } ?? "none")")
    }
    .overlay(alignment: .topLeading) { PositionReadout(model: model) }
    .overlay(alignment: .topTrailing) { ControlsReadout(model: model) }
    #endif
  }
}

@MainActor
private final class ModelSource {
  private let build: () -> PlayerModel?
  private(set) lazy var model: PlayerModel? = build()

  init(_ build: @escaping () -> PlayerModel?) {
    self.build = build
  }
}

#if DEBUG
private struct ControlsReadout: View {
  let model: PlayerModel
  @State private var actions = 0

  var body: some View {
    Color.clear
      .frame(width: 1, height: 1)
      .accessibilityElement()
      .accessibilityIdentifier("controlsState")
      .accessibilityValue(
        "leaves=\(model.leaveRequests) bar=\(model.transportBarVisible ? 1 : 0) actions=\(actions)"
      )
      .task {
        while !Task.isCancelled {
          actions = model.contextualActionCount
          try? await Task.sleep(for: .milliseconds(250))
        }
      }
  }
}
#endif
