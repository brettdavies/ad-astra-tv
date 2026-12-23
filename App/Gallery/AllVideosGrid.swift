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
  let focus: FocusState<String?>.Binding
  let onAppearing: (String) -> Void
  let onSelect: (Video) -> Void

  @Environment(\.dynamicTypeSize) private var textSize

  private var columns: [GridItem] {
    let count = textSize.isAccessibilitySize ? 3 : 4
    return Array(repeating: GridItem(.fixed(Self.cellWidth), spacing: Self.spacing, alignment: .topLeading), count: count)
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
            .padding(.top, 34 - 36)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("month-\(group.id)")
        }
      }
    }
    .scrollTargetLayout()
    .focusSection()
  }

  private func cell(_ video: Video) -> some View {
    StillRowButton(
      item: StillRowItem(
        video: video, placeSeconds: places.place(for: video.id), now: now, calendar: calendar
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
