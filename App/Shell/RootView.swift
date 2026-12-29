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
    switch model.base {
    case .opening: OpeningView(time: model.services.time)
    case .trouble: TroubleView(model: model)
    default:
      NavigationStack(path: Binding { model.path } set: { model.stackChanged(to: $0) }) {
        GalleryScreen(model: model)
          .navigationDestination(for: Page.self) { page($0.screen).id($0) }
      }
    }
  }

  @ViewBuilder private func page(_ screen: Screen) -> some View {
    switch screen {
    case .opening, .trouble, .gallery: EmptyView()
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
    case let .mission(place): MissionScreen(model: model, place: place)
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
  @State private var shownAt = ContinuousClock.now
  @State private var back = -1

  /// `back`: milliseconds from the last change of page to the last Back.
  var body: some View {
    TimelineView(.periodic(from: .now, by: 0.5)) { _ in
      DebugReadout(identifier: "shellState", value: "screens=\(model.history.joined(separator: ">")) players=\(StreamPlayer.openCount) back=\(back)")
    }
    .onChange(of: model.history.count) { shownAt = .now }
    .background(PressObserver(pressTypes: [.menu]) { back = Int((ContinuousClock.now - shownAt) / .milliseconds(1)) })
  }
}
#endif
