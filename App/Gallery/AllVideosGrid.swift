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
  let onSelect: (Video) -> Void
  var columnCount: Int?
  var chosenPosition: (String) -> Int? = { _ in nil }
  var fadesUnchosen = false
  var landing: (Video) -> StillRowItem.Landing? = { _ in nil }
  let arrows: StillArrows
  /// Closer rows, so that a heading under two of them shows at the bottom of the screen.
  var isCompact = false

  @Environment(\.dynamicTypeSize) private var textSize
  @Environment(\.noticeCover) private var cover

  static func columnCount(for size: DynamicTypeSize) -> Int { size.isAccessibilitySize ? 3 : 4 }

  /// At the largest text sizes the usual columns get wider stills, narrower on a compact page so
  /// that its first row fits under its header; a page that sets fewer keeps the usual still.
  static func cellWidth(for size: DynamicTypeSize, columns: Int, isCompact: Bool = false) -> CGFloat {
    size.isAccessibilitySize && columns == columnCount(for: size) ? (isCompact ? 445 : 500) : 410
  }

  private var cellWidth: CGFloat { Self.cellWidth(for: textSize, columns: count, isCompact: isCompact) }

  private var count: Int { columnCount ?? Self.columnCount(for: textSize) }

  private var columns: [GridItem] {
    Array(
      repeating: GridItem(.fixed(cellWidth), spacing: Self.spacing, alignment: .topLeading),
      count: count
    )
  }

  var body: some View {
    LazyVGrid(columns: columns, alignment: .leading, spacing: isCompact ? 24 : 36) {
      ForEach(groups) { group in
        Section {
          ForEach(group.videos) { cell($0) }
        } header: {
          Text(group.title)
            .typeStyle(.headline)
            .foregroundStyle(Palette.coolWhite)
            .padding(.bottom, isCompact && textSize.isAccessibilitySize ? -12 : 0)
            // Room under a caption of three lines. The first heading needs none.
            .padding(.top, group.id == groups.first?.id ? 0 : 20)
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
    .onGeometryChange(for: CGRect?.self) { [isFocused = focus.wrappedValue == video.id] proxy in
      isFocused ? StillRowButtonStyle.focusedFrame(of: proxy.frame(in: .global)) : nil
    } action: { cover?.note(video.id, frame: $0) }
    .remoteArrows(arrows, on: video.id)
    .id(video.id)
  }
}
