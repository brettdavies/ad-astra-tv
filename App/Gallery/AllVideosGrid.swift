import AdAstraCore
import SwiftUI

struct AllVideosGrid: View {
  static let cellWidth: CGFloat = 410
  static let spacing: CGFloat = 40

  let groups: [MonthGroup]
  let isDimmed: Bool
  let now: Date
  let calendar: Calendar
  let places: SavedPlaces
  let showsDates: Bool
  let returnTarget: String?
  let focus: FocusState<String?>.Binding
  let onAppearing: (String) -> Void
  let onSelect: (Video) -> Void

  @Environment(\.dynamicTypeSize) private var textSize

  static func columnCount(for size: DynamicTypeSize) -> Int { size.isAccessibilitySize ? 3 : 4 }

  private var columns: [GridItem] {
    Array(
      repeating: GridItem(.fixed(Self.cellWidth), spacing: Self.spacing, alignment: .topLeading),
      count: Self.columnCount(for: textSize)
    )
  }

  var body: some View {
    LazyVGrid(columns: columns, alignment: .leading, spacing: 36) {
      ForEach(groups) { group in
        Section {
          ForEach(group.videos) { cell($0) }
        } header: {
          Text(group.title)
            .typeStyle(.headline)
            .foregroundStyle(Palette.coolWhite)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("month-\(group.id)")
        }
      }
    }
    .scrollTargetLayout()
    .focusSection()
    .defaultFocus(focus, returnTarget, priority: .userInitiated)
  }

  private func cell(_ video: Video) -> some View {
    StillRowButton(
      item: StillRowItem(
        video: video, placeSeconds: places.place(for: video.id), now: now, calendar: calendar, showsDate: showsDates
      ),
      width: Self.cellWidth, isDimmed: isDimmed
    ) {
      onSelect(video)
    }
    .focused(focus, equals: video.id)
    .id(video.id)
    .onAppear { onAppearing(video.id) }
  }
}
