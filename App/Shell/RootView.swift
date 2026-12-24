import AdAstraCore
import SwiftUI

struct RootView: View {
  let model: AppModel
  @Environment(\.scenePhase) private var scenePhase

  var body: some View {
    ZStack {
      Palette.nearBlack.ignoresSafeArea()
      content
    }
    .background(PressObserver(countsFocusMoves: true) { model.pressed() })
    .alert(
      model.alert?.title ?? "", isPresented: alertIsShown, presenting: model.alert,
      actions: { alert in actions(for: alert) }, message: { alert in Text(alert.message) }
    )
    .onOpenURL { model.handle(url: $0) }
    .onChange(of: scenePhase) { _, phase in model.scenePhaseChanged(phase) }
    .onAppear { model.start() }
    #if DEBUG
    .overlay(alignment: .topLeading) { ShellReadout(model: model) }
    #endif
  }

  @ViewBuilder private var content: some View {
    switch model.screen {
    case .opening: OpeningView()
    case .trouble: TroubleView(model: model)
    case let .gallery(focus): GalleryScreen(model: model, focus: focus).id(model.screenNumber)
    case let .player(player, _):
      PlayerStage(
        player: player, still: model.openingStill, pictureShown: { model.openingStill != nil }, time: model.services.time
      )
    case let .multiview(start): MultiviewScreen(model: model, start: start)
    case let .countdown(launchID): CountdownScreen(model: model, launchID: launchID)
    case .settings: SettingsScreen(model: model)
    case let .allVideos(focus): AllVideosScreen(model: model, focus: focus)
    case .launchTogether: TogetherScreen(model: model)
    }
  }

  private var alertIsShown: Binding<Bool> {
    Binding(get: { model.alert != nil }, set: { if !$0 { model.dismissAlert() } })
  }

  @ViewBuilder private func actions(for alert: AppAlert) -> some View {
    switch alert {
    case let .couldNotReconnect(video):
      Button("Try Again") { model.handle(.watch(video, WatchOptions())) }
      Button("Not Now", role: .cancel) {}
    case .cannotPlay:
      Button("OK", role: .cancel) {}
    }
  }
}

private struct PlayerStage: View {
  static let fadeSeconds = 0.35

  let player: PlayerModel
  let still: Video?
  let pictureShown: @MainActor () -> Bool
  let time: any TimeSource

  var body: some View {
    ZStack {
      if still == nil {
        PlayerScreen(model: player)
          .id(ObjectIdentifier(player))
      }
      if let still {
        OpeningStill(video: still, time: time)
          .id(still.id)
          .transition(.opacity)
      }
    }
    .animation(.easeOut(duration: Self.fadeSeconds), value: still?.id)
    .background(BackGuard(player: player, pictureShown: pictureShown))
  }
}

#if DEBUG
private struct ShellReadout: View {
  let model: AppModel

  var body: some View {
    TimelineView(.periodic(from: .now, by: 0.5)) { _ in
      Color.clear
        .frame(width: 1, height: 1)
        .accessibilityElement()
        .accessibilityIdentifier("shellState")
        .accessibilityValue("screens=\(model.history.joined(separator: ">")) players=\(StreamPlayer.openCount)")
    }
  }
}
#endif
