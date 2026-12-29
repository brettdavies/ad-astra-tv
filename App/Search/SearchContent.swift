import AdAstraCore
import SwiftUI

struct SearchContent: View {
  static let noMatch = TroubleNotice(title: "No Videos Found", message: "Check the spelling, or try fewer words.", button: nil)

  let results: [Video]?
  let described: Video?
  let notice: TroubleNotice?
  let columns: Int
  let now: Date
  let calendar: Calendar
  let places: SavedPlaces?
  let returnTarget: String?
  let focus: FocusState<String?>.Binding
  @Binding var position: ScrollPosition
  @Binding var gridWidth: CGFloat
  let onAppearing: (String) -> Void
  let onSelect: (Video) -> Void
  let onNoticeButton: (TroubleButton) async -> Void

  private let assistive = AssistiveState.shared

  static func columnCount(for size: DynamicTypeSize, width: CGFloat) -> Int {
    let usual = AllVideosGrid.columnCount(for: size)
    guard width > 0 else { return usual }
    let still = AllVideosGrid.cellWidth(for: size, columns: usual)
    return min(usual, max(1, Int((width + AllVideosGrid.spacing) / (still + AllVideosGrid.spacing))))
  }

  static func countLine(_ count: Int) -> String {
    count == 1 ? "1 video" : "\(count) videos"
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) { content }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 60)
    }
    .scrollPosition($position)
    // A card in focus grows past the edge. Widening the page for it instead gives it an inset it can scroll sideways into.
    .scrollClipDisabled()
    // The scroll view grows as wide as its columns. The frame keeps the room there is, so too many columns can't confirm themselves.
    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { gridWidth = $0 }
  }

  @ViewBuilder private var content: some View {
    if let notice {
      TroubleNoticeView(notice: notice, wantsFocus: notice.button == .tryAgain, onButton: onNoticeButton)
    } else if let results, results.isEmpty {
      TroubleNoticeView(notice: Self.noMatch, isCentered: true).padding(.top, 120)
    } else if let results {
      FocusedVideoLine(video: described)
        .padding(.bottom, 20)
        .zIndex(1)
      AllVideosGrid(
        groups: [MonthGroups.single(title: Self.countLine(results.count), videos: results)], isDimmed: false, now: now,
        calendar: calendar, places: places, returnTarget: returnTarget, focus: focus, onAppearing: onAppearing,
        onSelect: onSelect, columnCount: columns
      )
    } else {
      Text("Search all videos by title and description.")
        .typeStyle(.body)
        .foregroundStyle(Palette.text(.supporting, increaseContrast: assistive.increaseContrast))
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, 120)
    }
  }
}
