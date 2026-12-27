import AdAstraCore
import SwiftUI

struct AllVideosGrid: View {
  static let spacing: CGFloat = 40

  let groups: [MonthGroup]
  let isDimmed: Bool
  let now: Date
  let calendar: Calendar
  let places: SavedPlaces?
  let returnTarget: String?
  let focus: FocusState<String?>.Binding
  let onAppearing: (String) -> Void
  let onSelect: (Video) -> Void
  var columnCount: Int?
  var chosenPosition: (String) -> Int? = { _ in nil }
  var fadesUnchosen = false
  var landing: (Video) -> StillRowItem.Landing? = { _ in nil }
  var onMove: (String, MoveCommandDirection) -> Void = { _, _ in }

  @Environment(\.dynamicTypeSize) private var textSize

  static func columnCount(for size: DynamicTypeSize) -> Int { size.isAccessibilitySize ? 3 : 4 }

  /// At the largest text sizes the usual columns get wider stills, as wide as lets the first row of Browse Videos fit
  /// under its header; a page that sets fewer keeps the usual still.
  static func cellWidth(for size: DynamicTypeSize, columns: Int) -> CGFloat {
    size.isAccessibilitySize && columns == columnCount(for: size) ? 500 : 410
  }

  private var cellWidth: CGFloat { Self.cellWidth(for: textSize, columns: count) }

  private var count: Int { columnCount ?? Self.columnCount(for: textSize) }

  private var columns: [GridItem] {
    Array(
      repeating: GridItem(.fixed(cellWidth), spacing: Self.spacing, alignment: .topLeading),
      count: count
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
    let position = chosenPosition(video.id)
    return StillRowButton(
      item: StillRowItem(
        video: video, placeSeconds: places?.place(for: video.id), now: now, calendar: calendar,
        chosenPosition: position, landing: landing(video)
      ),
      width: cellWidth, isDimmed: isDimmed, looksDimmed: fadesUnchosen && position == nil
    ) {
      onSelect(video)
    }
    .focused(focus, equals: video.id)
    .onMoveCommand { direction in
      onMove(video.id, direction)
      guard direction == .down, let below = MonthGroups.nearestBelow(video.id, in: groups, columns: count) else { return }
      focus.wrappedValue = below
    }
    .id(video.id)
    .onAppear { onAppearing(video.id) }
  }
}
