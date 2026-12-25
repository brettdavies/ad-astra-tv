import AdAstraCore
import SwiftUI

struct VideosTabView: View {
  static let width: CGFloat = 1920
  private static let regularHeight: CGFloat = 268
  private static let largeTextHeight: CGFloat = 300

  let state: VideosTabState

  @Environment(\.dynamicTypeSize) private var textSize
  @FocusState private var focused: GalleryFocus?
  @State private var reload = 0

  static func height(largeText: Bool) -> CGFloat { largeText ? largeTextHeight : regularHeight }

  var body: some View {
    let services = state.services
    let row = services.galleryRow(at: state.now)
    Group {
      if row.isEmpty {
        Text(
          TroubleRules.tabLine(
            catalog: services.catalog.state.catalog, filters: services.preferences.filters, now: state.now
          )
        )
        .typeStyle(.callout)
        .foregroundStyle(Palette.coolWhite)
        .padding(.horizontal, StillRowLayout.panel.margin)
        .frame(maxWidth: .infinity, minHeight: 146, alignment: .leading)
      } else {
        StillRow(
          items: items(for: row),
          focus: $focused, start: row.first.map { .video($0.id) }, layout: .panel, onSelect: state.onChoose
        )
      }
    }
    .frame(width: Self.width, alignment: .leading)
    .padding(.bottom, MomentsLayout.settledBottomInset)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("videosTab")
    .onAppear { reload += 1 }
    .assistiveSettings()
  }

  private func items(for row: [Video]) -> [StillRowItem] {
    _ = reload
    let places = state.services.savedPlaces
    return row.map { video in
      StillRowItem(
        video: video, placeSeconds: places.place(for: video.id), now: state.now, calendar: .autoupdatingCurrent,
        isPlaying: video.id == state.playingID
      )
    }
  }
}
