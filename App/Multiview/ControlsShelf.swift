import AdAstraCore
import SwiftUI

struct ControlsShelf: View {
  static let top: CGFloat = 596
  static let margin: CGFloat = 80

  let multiview: MultiviewModel
  var focus: FocusState<MultiviewFocus?>.Binding
  @Binding var pending: MultiviewFocus?
  private let assistive = AssistiveState.shared

  var body: some View {
    let controls = multiview.controls
    VStack(alignment: .leading, spacing: 8) {
      HStack(alignment: .firstTextBaseline, spacing: 40) {
        ShelfTitle(multiview: multiview, id: controls.subjectID, title: controls.title)
        Spacer(minLength: 0)
        Text(controls.heading)
          .typeStyle(.small)
          .foregroundStyle(Palette.text(.supporting, increaseContrast: assistive.increaseContrast))
          .lineLimit(1)
          .truncationMode(.tail)
          .layoutPriority(1)
          .accessibilityAddTraits(.isHeader)
          .accessibilityIdentifier("addVideoHeading")
        if let label = remoteLabel { RemoteLabelView(label: label).layoutPriority(2) }
      }
      #if DEBUG
      .overlay(alignment: .topLeading) {
        Color.clear
          .frame(width: 1, height: 1)
          .accessibilityElement()
          .accessibilityIdentifier("controlsRemoteLabel")
          .accessibilityValue(remoteLabel?.words ?? "none")
      }
      #endif
      .padding(.horizontal, Self.margin)
      ScrollView(.vertical) {
        VStack(alignment: .leading, spacing: 16) {
          AddVideoRow(
            videos: controls.row, emptyWords: AddVideoRow.emptyWords(in: multiview), services: multiview.services,
            focus: focus, pending: $pending, backHint: multiview.backHintTarget,
            isReplacing: controls.replaces, onChoose: { multiview.add($0) }
          )
          ButtonsRow(
            buttons: controls.buttons, selected: controls.selectedButton, focus: focus, pending: $pending,
            backHint: multiview.backHintTarget, onPress: { multiview.perform($0) }
          )
        }
        .padding(.horizontal, Self.margin)
        .padding(.top, 20)
      }
    }
    .frame(width: 1920, height: 1020 - Self.top, alignment: .topLeading)
    .offset(y: Self.top)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("controlsShelf")
  }

  /// With one picture Back leaves Multiview, so Done would lie; Select on that picture is what the remote offers.
  private var remoteLabel: RemoteLabel? {
    if multiview.canCloseControls { return .done }
    guard case .tile = focus.wrappedValue, multiview.showsFullScreenHint else { return nil }
    return .fullScreen
  }
}

private struct ButtonsRow: View {
  let buttons: [ControlButton]
  let selected: ControlButton?
  var focus: FocusState<MultiviewFocus?>.Binding
  @Binding var pending: MultiviewFocus?
  let backHint: MultiviewFocus?
  let onPress: (ControlButton) -> Void

  var body: some View {
    ScrollView(.horizontal) {
      HStack(spacing: GlassMetrics.buttonSpacing) {
        ForEach(buttons, id: \.self) { button in
          Button {
            onPress(button)
          } label: {
            label(button)
          }
          .buttonStyle(.capsuleGlass)
          .accessibilityLabel(button.spoken)
          .accessibilityHint(backHint == .button(button) ? ControlRules.pressBackWhenDone : "")
          .accessibilityAddTraits(isSelected(button) ? .isSelected : [])
          .accessibilityIdentifier("control-\(button.rawValue)")
          .multiviewFocus(.button(button), focus, pending: $pending)
        }
      }
      .padding(.vertical, 16)
    }
    .scrollClipDisabled()
  }

  private func isSelected(_ button: ControlButton) -> Bool {
    selected == button
  }

  private func label(_ button: ControlButton) -> some View {
    HStack(spacing: 12) {
      if isSelected(button) { Image(systemName: "checkmark") }
      Text(button.title)
    }
  }
}

private struct ShelfTitle: View {
  let multiview: MultiviewModel
  let id: String?
  let title: String

  var body: some View {
    HStack(spacing: 20) {
      Text(title)
        .typeStyle(.headline)
        .foregroundStyle(Palette.coolWhite)
        .lineLimit(1)
        .truncationMode(.tail)
      if let tile = id.flatMap(multiview.tile) { ShelfStatus(tile: tile) }
    }
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("controlsTitle")
  }
}

/// The one part of the shelf that changes every second.
private struct ShelfStatus: View {
  let tile: TileModel
  private let assistive = AssistiveState.shared

  var body: some View {
    HStack(spacing: 20) {
      if let words = TileWords.status(tile.phase) {
        Text(words)
      } else if tile.video.isLive {
        if let behind = tile.behind { Text(behind) } else { LiveBadge() }
      } else if let progress = tile.readout.progress {
        Text(progress)
      }
      if tile.phase == .playing, tile.video.isLive, let headsUp = tile.headsUp {
        Text(headsUp).accessibilityLabel(LaunchWords.spoken(headsUp))
      }
    }
    .typeStyle(.caption)
    .foregroundStyle(Palette.text(.supporting, increaseContrast: assistive.increaseContrast))
    .lineLimit(1)
    .accessibilityIdentifier("controlsStatus")
  }
}
