import AdAstraCore
import SwiftUI

struct TogetherList: View {
  let plan: TogetherPlan
  let removedLine: String?
  let apartLine: String?
  /// Counts the presses that can do nothing: Play/Pause while Start is off, and a fifth launch. Each one lights up the
  /// words that say how many to choose.
  let nudges: Int
  let focus: FocusState<String?>.Binding
  let defaultTarget: String?
  let top: CGFloat
  let onRemove: (Video) -> Void
  let onStart: () -> Void
  /// Up from the top of the list, which has nothing above it but the live notice.
  let onUpFromTop: () -> Void

  @Environment(\.dynamicTypeSize) private var textSize
  @State private var nudgeOpacity: Double?
  private let assistive = AssistiveState.shared

  private var isLarge: Bool { textSize.isAccessibilitySize }

  var body: some View {
    ViewThatFits(in: .vertical) {
      panel(scrolls: false)
      panel(scrolls: true)
    }
    .padding(.top, top)
    .padding(.bottom, StillRow.margin / 2)
    .frame(maxHeight: .infinity, alignment: .top)
    .focusSection()
    .defaultFocus(focus, defaultTarget, priority: .userInitiated)
    .padding(.trailing, StillRow.margin)
    .task(id: nudges) { await lightUp() }
  }

  /// Dims first, so that the light also shows on text that is at full white already.
  private func lightUp() async {
    guard nudges > 0 else { return }
    nudgeOpacity = 0.3
    do {
      try await Task.sleep(for: .milliseconds(120))
      withAnimation(.easeOut(duration: 0.3)) { nudgeOpacity = 1 }
      try await Task.sleep(for: .seconds(1.5))
      withAnimation(.easeOut(duration: 0.3)) { nudgeOpacity = nil }
    } catch {}
  }

  private var nudged: Color? { nudgeOpacity.map { Palette.coolWhite.opacity($0) } }

  private func panel(scrolls: Bool) -> some View {
    VStack(alignment: .leading, spacing: 16) {
      if scrolls { fittedPlaces } else { places(empty: emptyCount) }
      startButton
      if let apartLine {
        Text(apartLine)
          .typeStyle(.captionSmall)
          .foregroundStyle(Palette.text(.supporting, increaseContrast: assistive.increaseContrast))
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .padding(24)
    .frame(width: TogetherLayout.listWidth(for: textSize), alignment: .topLeading)
    .frame(maxHeight: scrolls ? .infinity : nil, alignment: .top)
    .glassSurface(in: RoundedRectangle(cornerRadius: 30))
  }

  private var emptyCount: Int { max(0, TogetherChoices.limit - plan.listed.count) }

  /// As many empty places as there is room for whole. The list scrolls once the launches alone don't fit.
  private var fittedPlaces: some View {
    ViewThatFits(in: .vertical) {
      ForEach(Array((0 ... emptyCount).reversed()), id: \.self) { places(empty: $0) }
      ScrollView(showsIndicators: false) { places(empty: 0) }
    }
    .frame(maxHeight: .infinity, alignment: .top)
  }

  private func places(empty: Int) -> some View {
    let rows = plan.listed
    return VStack(alignment: .leading, spacing: 12) {
      Text(plan.heading)
        .typeStyle(.callout)
        .foregroundStyle(plan.line.isEmpty ? nudged ?? Palette.coolWhite : Palette.coolWhite)
      Text(plan.line)
        .typeStyle(.captionSmall)
        .foregroundStyle(nudged ?? Palette.text(.supporting, increaseContrast: assistive.increaseContrast))
        .padding(.bottom, 4)
      if let removedLine {
        Text(removedLine)
          .typeStyle(.captionSmall)
          .foregroundStyle(Palette.coolWhite)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.bottom, 4)
          .accessibilityIdentifier("removedLine")
      }
      ForEach(Array(rows.enumerated()), id: \.element.id) { index, video in
        TogetherRow(
          video: video, position: plan.chosen.isEmpty ? nil : index + 1, showsStill: !isLarge, focus: focus
        ) {
          onRemove(video)
        }
        .leavesListTop(if: index == 0, to: onUpFromTop)
      }
      ForEach(0 ..< empty, id: \.self) { _ in TogetherEmptyRow() }
    }
  }

  private var startButton: some View {
    Button(action: onStart) { Text("Start").typeStyle(.callout) }
      .buttonStyle(TogetherStartStyle())
      .disabled(!plan.canStart)
      .focused(focus, equals: TogetherLayout.startID)
      .leavesListTop(if: plan.chosen.isEmpty, to: onUpFromTop)
      .accessibilityLabel(TogetherWords.startLabel(for: plan.start))
      .accessibilityHint(plan.canStart ? "" : TogetherWords.startHint(chosen: plan.chosen.count) ?? "")
      .accessibilityIdentifier(TogetherLayout.startID)
  }
}

private extension View {
  func leavesListTop(if isTop: Bool, to onUp: @escaping () -> Void) -> some View {
    remoteArrows(isTop ? ArrowTable.togetherListTop : nil) { move, _ in
      switch move {
      case .lastMenu: onUp()
      }
    }
  }
}
