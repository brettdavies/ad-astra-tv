import AdAstraCore
import SwiftUI

struct MultiviewScreen: View {
  let model: AppModel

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

  @FocusState private var focus: MultiviewFocus?
  @State private var pending: MultiviewFocus?
  @ScaledMetric(relativeTo: .body) private var strip = TileLayout.titleHeight
  private let assistive = AssistiveState.shared

  private var isOpen: Bool { multiview.controls.isOpen }
  private var slide: Animation { .easeOut(duration: assistive.reduceMotion ? ReducedMotion.duration : 0.45) }

  private var shelfTop: CGFloat { TileLayout.controlsTop(strip: strip) }

  private var frames: [TileFrame] {
    let all = TileLayout.frames(forPictures: max(2, multiview.tiles.count), strip: strip)
    return isOpen ? TileLayout.lifted(all) : all
  }

  var body: some View {
    ZStack(alignment: .topLeading) {
      Palette.nearBlack
      pictures
      if !isOpen {
        LiveLineView(multiview: multiview, strip: strip)
        SharedClockView(
          clock: multiview.together.readout,
          frame: TogetherRules.clockFrame(
            forPictures: multiview.tiles.count, strip: strip, mode: multiview.together.mode,
            usesTerms: multiview.together.usesTerms
          )
        )
      }
      ControlsHint(multiview: multiview, strip: strip)
      if isOpen { ControlsShelf(multiview: multiview, top: shelfTop, focus: $focus, pending: $pending) }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .ignoresSafeArea()
    .notesPresses(in: multiview)
    .onAppear { applyRequest() }
    .onChange(of: multiview.focusRequest) { applyRequest() }
    .onChange(of: focus) { _, new in
      if pending == new { pending = nil }
      multiview.focusMoved(to: new)
    }
    // Play/Pause answers the same wherever the focus is among the pictures.
    .remotePlayPause(PicturesSituation.picture) { act in
      switch act {
      case .toggles: multiview.togglePlayPause()
      case .closesControls, .cancelsReplacing, .leavesMode: app.exitPressedOnSplit()
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("multiview")
    #if DEBUG
    .overlay(alignment: .topLeading) { MultiviewReadout(multiview: multiview) }
    .overlay(alignment: .topLeading) { TogetherReadout(clock: multiview.together.readout) }
    #endif
  }

  private var pictures: some View {
    let shown = frames
    return ZStack(alignment: .topLeading) {
      ForEach(Array(multiview.tiles.enumerated()), id: \.element.id) { index, tile in
        if shown.indices.contains(index) {
          TileButton(
            app: app, multiview: multiview, tile: tile, frame: shown[index],
            showsTitle: !isOpen || (TileLayout.liftedKeepsTitles(strip: strip) && tile.id != multiview.controls.subjectID),
            focus: $focus, pending: $pending
          )
          .offset(x: shown[index].picture.x, y: shown[index].picture.y)
        }
      }
      if multiview.tiles.count == 1, shown.count > 1 { EmptySlot(frame: shown[1]) }
    }
    .animation(slide, value: shown)
    .frame(width: 1920, height: isOpen ? shelfTop : 1080, alignment: .topLeading)
    .focusSection()
  }

  private func applyRequest() {
    guard let request = multiview.focusRequest else { return }
    multiview.focusRequest = nil
    focus = request.target
    pending = request.target
  }
}

private struct EmptySlot: View {
  let frame: TileFrame

  var body: some View {
    ZStack {
      Palette.stillGray
      Image(systemName: "plus").typeStyle(.title2).foregroundStyle(Palette.coolWhite.opacity(0.6))
    }
    .frame(width: frame.picture.width, height: frame.picture.height)
    .clipShape(RoundedRectangle(cornerRadius: 8))
    .offset(x: frame.picture.x, y: frame.picture.y)
    .accessibilityHidden(true)
  }
}

private struct TileButton: View {
  let app: AppModel
  let multiview: MultiviewModel
  let tile: TileModel
  let frame: TileFrame
  let showsTitle: Bool
  var focus: FocusState<MultiviewFocus?>.Binding
  @Binding var pending: MultiviewFocus?

  var body: some View {
    Button {
      if multiview.pressed(tile.id) { app.openTile(tile.id) }
    } label: {
      TileView(multiview: multiview, tile: tile, frame: frame, showsTitle: showsTitle)
    }
    .buttonStyle(TileButtonStyle())
    .multiviewFocus(.tile(tile.id), focus, pending: $pending)
    .remoteArrows(PicturesSituation.picture) { move, direction in
      switch move {
      case .opensControls:
        if direction == .up { multiview.upPressed(on: tile.id) } else { multiview.downPressed(on: tile.id) }
      }
    }
    .accessibilityActions {
      if !multiview.controls.isOpen { Button("Show Controls") { multiview.showControls(for: tile.id) } }
    }
  }
}

private struct TileButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .pressDip(configuration.isPressed)
      .focusEffectDisabled()
  }
}

#if DEBUG
private struct MultiviewReadout: View {
  let multiview: MultiviewModel

  var body: some View {
    TimelineView(.periodic(from: .now, by: 0.5)) { _ in
      DebugReadout(identifier: "multiviewState", value: readout)
    }
  }

  private var readout: String {
    let tiles = multiview.tiles.map { "\($0.id):\($0.phase):\($0.player.state):\($0.player.isMuted ? "muted" : "sound")" }
    let controls = multiview.controls.isOpen ? "open" : "closed"
    let list = tiles.joined(separator: ",")
    let hint = multiview.showsHint ? "shown" : "hidden"
    let fullScreen = multiview.showsHint && multiview.showsFullScreenHint ? "shown" : "hidden"
    return "sound=\(multiview.soundID ?? "none") tiles=\(list) players=\(StreamPlayer.openCount) controls=\(controls) hint=\(hint) fullScreen=\(fullScreen)"
  }
}
#endif
