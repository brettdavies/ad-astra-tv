import AdAstraCore
import SwiftUI

struct MultiviewScreen: View {
  let model: AppModel
  let start: MultiviewStart

  var body: some View {
    if let multiview = model.multiview {
      MultiviewStage(app: model, multiview: multiview)
        .id(ObjectIdentifier(multiview))
    } else {
      Palette.nearBlack.ignoresSafeArea()
    }
  }
}

private struct MultiviewStage: View {
  let app: AppModel
  let multiview: MultiviewModel

  @FocusState private var focused: String?
  @State private var isArmed = false

  var body: some View {
    ZStack(alignment: .topLeading) {
      Palette.nearBlack
      ForEach(Array(zip(multiview.tiles, multiview.session.frames)), id: \.0.id) { tile, frame in
        TileButton(app: app, multiview: multiview, tile: tile, frame: frame, focused: $focused)
          .offset(x: frame.picture.x, y: frame.picture.y)
      }
      if let line = multiview.moreLine { moreLine(line) }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .ignoresSafeArea()
    .defaultFocus($focused, multiview.soundID)
    .onAppear { focused = multiview.soundID }
    .onChange(of: focused) { _, new in focusMoved(to: new) }
    .onChange(of: multiview.soundID) { _, new in
      if let new, focused != new { focused = new }
    }
    .onPlayPauseCommand { multiview.togglePlayPause() }
    // tvOS keeps sending Back here after a tile opens full screen, until focus moves off the removed tile.
    .onExitCommand { app.exitPressedOnSplit() }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("multiview")
    #if DEBUG
    .overlay(alignment: .topLeading) { MultiviewReadout(multiview: multiview) }
    #endif
  }

  private func focusMoved(to id: String?) {
    guard let id else { return }
    guard isArmed else {
      if id == multiview.soundID { isArmed = true } else { focused = multiview.soundID }
      return
    }
    multiview.moved(to: id)
  }

  private func moreLine(_ line: String) -> some View {
    Text(line)
      .typeStyle(.caption)
      .foregroundStyle(Palette.coolWhite.opacity(0.8))
      .heldToTileTextSize()
      .lineLimit(1)
      .frame(width: 900, height: 32)
      .offset(x: 510, y: 522)
      .accessibilityIdentifier("moreLive")
  }
}

private struct TileButton: View {
  let app: AppModel
  let multiview: MultiviewModel
  let tile: TileModel
  let frame: TileFrame
  var focused: FocusState<String?>.Binding

  var body: some View {
    Button {
      app.openTile(tile.id)
    } label: {
      TileView(multiview: multiview, tile: tile, frame: frame)
    }
    .buttonStyle(TileButtonStyle())
    .focused(focused, equals: tile.id)
  }
}

private struct TileButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .focusEffectDisabled()
  }
}

#if DEBUG
private struct MultiviewReadout: View {
  let multiview: MultiviewModel

  var body: some View {
    TimelineView(.periodic(from: .now, by: 0.5)) { _ in
      Color.clear
        .frame(width: 1, height: 1)
        .accessibilityElement()
        .accessibilityIdentifier("multiviewState")
        .accessibilityValue(readout)
    }
  }

  private var readout: String {
    let tiles = multiview.tiles.map { "\($0.id):\($0.phase):\($0.player.state):\($0.player.isMuted ? "muted" : "sound")" }
    return "sound=\(multiview.soundID ?? "none") tiles=\(tiles.joined(separator: ",")) players=\(StreamPlayer.openCount)"
  }
}
#endif
