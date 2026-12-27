import AdAstraCore
import SwiftUI

struct AddVideoRow: View {
  /// One sentence when the saved choice alone leaves nothing to add.
  static func emptyWords(in multiview: MultiviewModel) -> String? {
    let services = multiview.services
    guard multiview.controls.isOpen, multiview.controls.row.isEmpty, !multiview.together.isOn, let catalog = services.catalog.state.catalog else {
      return nil
    }
    let showing = multiview.tiles.map(\.id)
    func row(_ filters: VideoFilters) -> [Video] {
      ControlRules.row(in: catalog, filters: filters, showing: showing, lead: nil, now: services.time.now)
    }
    let filters = services.preferences.filters
    return TroubleRules.hiddenWords(shown: row(filters), all: row(VideoFilters()), filters: filters)
  }

  let videos: [Video]
  let emptyWords: String?
  let services: AppServices
  var focus: FocusState<MultiviewFocus?>.Binding
  @Binding var pending: MultiviewFocus?
  let backHint: MultiviewFocus?
  let isReplacing: Bool
  let onChoose: (Video) -> Void

  @Environment(\.dynamicTypeSize) private var typeSize
  private let assistive = AssistiveState.shared

  private static let layout = StillRowLayout.panel

  private var largeText: Bool { typeSize.isAccessibilitySize }
  private var stillWidth: CGFloat { largeText ? 340 : 260 }

  var body: some View {
    if let emptyWords {
      Text(emptyWords)
        .typeStyle(.callout)
        .foregroundStyle(Palette.text(.primary, increaseContrast: assistive.increaseContrast))
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 20)
        .accessibilityIdentifier("addVideoEmpty")
    } else {
      row
    }
  }

  private var row: some View {
    ScrollView(.horizontal) {
      HStack(alignment: .top, spacing: 40) {
        ForEach(videos) { video in card(StillRowItem(
          video: video, placeSeconds: services.savedPlaces.place(for: video.id), now: services.time.now,
          calendar: .current
        )) }
      }
      .padding(.top, largeText ? 8 : 14)
      .padding(.bottom, 8)
    }
    .scrollClipDisabled()
    .focusSection()
    .accessibilityIdentifier("addVideoRow")
  }

  private func card(_ item: StillRowItem) -> some View {
    Button {
      onChoose(item.video)
    } label: {
      StillCard(
        // A date in large text would push the focused still out of the shelf.
        title: item.video.title, kind: largeText ? "" : item.caption, pictureURL: item.pictureURL,
        isLive: item.isLive, progress: item.progress, width: stillWidth,
        titleLines: Self.layout.titleLines(largeText: largeText), kindLines: 2
      )
      .fixedSize(horizontal: false, vertical: Self.layout.fixesHeight)
    }
    .buttonStyle(StillRowButtonStyle(stillWidth: stillWidth))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(isReplacing ? "Replace with" : "Add") \(item.label)")
    .accessibilityHint(backHint == .row(item.id) ? ControlRules.pressBackWhenDone : "")
    .accessibilityIdentifier("add-\(item.id)")
    .accessibilityAddTraits(.isButton)
    .multiviewFocus(.row(item.id), focus, pending: $pending)
  }
}
