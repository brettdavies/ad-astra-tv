import AdAstraCore
import SwiftUI

struct AddVideoRow: View {
  static let nothingToAdd = "Nothing to add. Broadcasts and Videos are off."

  /// The row says why it is empty only when both kinds are off, no mode narrows it, and nothing is live.
  static func emptyWords(in multiview: MultiviewModel) -> String? {
    let filters = multiview.services.preferences.filters
    guard multiview.controls.isOpen, multiview.controls.row.isEmpty, !multiview.together.isOn,
          !filters.showsBroadcasts, !filters.showsVideos
    else { return nil }
    return nothingToAdd
  }

  let videos: [Video]
  let emptyWords: String?
  let services: AppServices
  var focus: FocusState<MultiviewFocus?>.Binding
  @Binding var pending: MultiviewFocus?
  let isReplacing: Bool
  let onChoose: (Video) -> Void

  @Environment(\.dynamicTypeSize) private var typeSize
  private let assistive = AssistiveState.shared

  private static let layout = StillRowLayout.panel

  private var largeText: Bool { typeSize.isAccessibilitySize }
  private var stillWidth: CGFloat { largeText ? 410 : 260 }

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
      .padding(.vertical, 20)
    }
    .scrollClipDisabled()
    .accessibilityIdentifier("addVideoRow")
  }

  private func card(_ item: StillRowItem) -> some View {
    Button {
      onChoose(item.video)
    } label: {
      StillCard(
        title: item.video.title, kind: "", pictureURL: item.pictureURL, isLive: item.isLive,
        progress: item.progress, width: stillWidth, titleLines: Self.layout.titleLines(largeText: largeText)
      )
      .fixedSize(horizontal: false, vertical: Self.layout.fixesHeight)
    }
    .buttonStyle(StillRowButtonStyle(stillWidth: stillWidth))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(isReplacing ? "Replace with" : "Add") \(item.label)")
    .accessibilityIdentifier("add-\(item.id)")
    .accessibilityAddTraits(.isButton)
    .multiviewFocus(.row(item.id), focus, pending: $pending)
  }
}
