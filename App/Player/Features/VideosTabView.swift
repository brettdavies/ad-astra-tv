import AdAstraCore
import SwiftUI

struct VideosTabView: View {
  static let width: CGFloat = 1760
  private static let regularHeight: CGFloat = 252
  private static let largeTextHeight: CGFloat = 300

  let state: VideosTabState

  @Environment(\.dynamicTypeSize) private var textSize
  @FocusState private var focused: GalleryFocus?
  @State private var reload = 0

  static func height(largeText: Bool) -> CGFloat { largeText ? largeTextHeight : regularHeight }

  static func row(in services: AppServices, now: Date) -> [Video] {
    guard let catalog = services.catalog.state.catalog else { return [] }
    return GalleryRules.row(in: catalog, filters: services.preferences.filters, now: now)
  }

  var body: some View {
    let services = state.services
    let row = Self.row(in: services, now: state.now)
    HStack(alignment: .top, spacing: 26) {
      VStack(alignment: .leading, spacing: 14) {
        FilterButtons(filters: filters)
      }
      .fixedSize()
      .padding(.top, StillRowLayout.panel.verticalInset)
      .focusSection()
      if row.isEmpty {
        Text(TroubleRules.tabLine(filters: services.preferences.filters))
          .typeStyle(.callout)
          .foregroundStyle(Palette.coolWhite)
          .frame(maxWidth: .infinity, minHeight: 146, alignment: .leading)
      } else {
        StillRow(
          items: items(for: row),
          focus: $focused, start: row.first.map { .video($0.id) }, layout: .panel, onSelect: state.onChoose
        )
      }
    }
    .frame(width: Self.width, alignment: .leading)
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

  private var filters: Binding<VideoFilters> {
    Binding(
      get: { state.services.preferences.filters },
      set: { state.services.preferences.filters = $0 }
    )
  }
}
