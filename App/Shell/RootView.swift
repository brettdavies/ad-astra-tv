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
          .navigationDestination(for: Page.self) { page($0.screen).modifier(PageBack(model: model)).id($0) }
      }
      .background(WindowBack(action: model.path.isEmpty ? nil : { model.backPressed() }))
    }
  }

  @ViewBuilder private func page(_ screen: Screen) -> some View {
    switch screen {
    case .opening, .trouble, .gallery, .coveredVideo, .coveredPictures: Palette.nearBlack.ignoresSafeArea()
    case let .player(player):
      PlayerStage(player: player, still: model.openingStill, time: model.services.time)
    case .multiview: MultiviewScreen(model: model)
    case let .countdown(launchID): CountdownScreen(model: model, launchID: launchID)
    case .settings: SettingsScreen(model: model)
    case let .settingsPage(page): SettingsPageScreen(model: model, page: page)
    case .allVideos: AllVideosScreen(model: model)
    case let .launchTogether(together): TogetherScreen(model: model, together: together)
    case .search: SearchScreen(model: model)
    case let .mission(video): MissionScreen(model: model, opened: video)
    }
  }
}

/// Answers Back for every page. An `onExitCommand` inside a page, such as going to its top, comes first. On the stack this
/// one would come before those and before the player's bar.
private struct PageBack: ViewModifier {
  let model: AppModel

  func body(content: Content) -> some View {
    content.onExitCommand(perform: model.leavesBackToTheSystem ? nil : { model.backPressed() })
  }
}

private struct PlayerStage: View {
  static let fadeSeconds = 0.35

  let player: PlayerModel
  let still: Video?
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
  }
}

#if DEBUG
private struct ShellReadout: View {
  let model: AppModel

  var body: some View {
    TimelineView(.periodic(from: .now, by: 0.5)) { _ in
      DebugReadout(identifier: "shellState", value: "screens=\(model.history.joined(separator: ">")) players=\(StreamPlayer.openCount)")
    }
    .onAppear { SlowFrames.shared.start() }
  }
}

/// Makes every frame take longer, so that a press can land between two moves of focus.
@MainActor
private final class SlowFrames: NSObject {
  static let shared = SlowFrames()
  private let seconds = UserDefaults.standard.double(forKey: "AATSlowFrames")
  private var link: CADisplayLink?

  func start() {
    guard seconds > 0, link == nil else { return }
    link = CADisplayLink(target: self, selector: #selector(wait))
    link?.add(to: .main, forMode: .common)
  }

  @objc private func wait() { Thread.sleep(forTimeInterval: seconds) }
}
#endif
