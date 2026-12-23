import AdAstraCore
import SwiftUI

struct AddVideoRow: View {
  let videos: [Video]
  let services: AppServices
  var focus: FocusState<MultiviewFocus?>.Binding
  @Binding var pending: MultiviewFocus?
  let isReplacing: Bool
  let onChoose: (Video) -> Void

  @Environment(\.dynamicTypeSize) private var typeSize

  private static let layout = StillRowLayout.panel

  private var largeText: Bool { typeSize.isAccessibilitySize }
  private var stillWidth: CGFloat { Self.layout.stillWidth(largeText: largeText) }

  var body: some View {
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
