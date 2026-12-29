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
    .modifier(RootAlert(model: model))
    .onOpenURL { model.handle(url: $0) }
    .onChange(of: scenePhase) { _, phase in model.scenePhaseChanged(phase) }
    .onAppear { model.start() }
    #if DEBUG
    .overlay(alignment: .topLeading) { ShellReadout(model: model) }
    #endif
  }

  @ViewBuilder private var content: some View {
    switch model.screen {
    case .opening: OpeningView(time: model.services.time)
    case .trouble: TroubleView(model: model)
    case let .gallery(focus): GalleryScreen(model: model, focus: focus).id(model.screenNumber)
    case let .player(player, _):
      PlayerStage(
        player: player, still: model.openingStill, pictureShown: { model.openingStill != nil }, time: model.services.time
      )
    case .multiview: MultiviewScreen(model: model)
    case let .countdown(launchID): CountdownScreen(model: model, launchID: launchID)
    case let .settings(focus, readingAt): SettingsScreen(model: model, start: focus, readingAt: readingAt)
    case let .allVideos(focus): AllVideosScreen(model: model, focus: focus)
    case .launchTogether: TogetherScreen(model: model)
    case let .search(focus): SearchScreen(model: model, focus: focus)
    case let .mission(place): MissionScreen(model: model, place: place).id(model.screenNumber)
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
      DebugReadout(identifier: "shellState", value: "screens=\(model.history.joined(separator: ">")) players=\(StreamPlayer.openCount)")
    }
  }
}
#endif
