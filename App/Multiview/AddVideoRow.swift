import AdAstraCore
import SwiftUI

struct AddVideoRow: View {
  let videos: [Video]
  let services: AppServices
  var focus: FocusState<MultiviewFocus?>.Binding
  @Binding var pending: MultiviewFocus?
  let backHint: MultiviewFocus?
  let isReplacing: Bool
  let onChoose: (Video) -> Void

  @Environment(\.dynamicTypeSize) private var typeSize

  private static let layout = StillRowLayout.panel

  private var largeText: Bool { typeSize.isAccessibilitySize }
  private var stillWidth: CGFloat { largeText ? 340 : 260 }

  var body: some View {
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
        title: item.video.title, caption: largeText ? "" : item.caption, pictureURL: item.pictureURL,
        isLive: item.isLive, progress: item.progress, width: stillWidth,
        titleLines: Self.layout.titleLines(largeText: largeText), captionLines: 2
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
