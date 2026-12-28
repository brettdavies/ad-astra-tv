import AdAstraCore
import SwiftUI

struct CountdownScreen: View {
  let model: AppModel
  let launchID: String

  var body: some View {
    CountdownContent(model: model, launchID: launchID)
      .id(launchID)
  }
}

private enum Field {
  case gallery
}

private struct CountdownContent: View {
  let model: AppModel
  @State private var countdown: CountdownModel
  @FocusState private var focus: Field?
  @Environment(\.dynamicTypeSize) private var textSize
  private let assistive = AssistiveState.shared

  init(model: AppModel, launchID: String) {
    self.model = model
    _countdown = State(
      initialValue: CountdownModel(
        launchID: launchID, model: model, holdsTimers: { AssistiveState.shared.holdsTimers }
      )
    )
  }

  var body: some View {
    ZStack {
      CountdownPicture(
        picture: countdown.turns.picture, turn: countdown.turns.number, shown: $countdown.shownPicture,
        onFailure: countdown.loadFailed
      )
      page
    }
    .overlay(alignment: .top) {
      if hasNotice { notice }
    }
    .defaultFocus($focus, .gallery)
    .onExitCommand(perform: leave)
    .task { countdown.start() }
    .onDisappear { countdown.stop() }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("countdown")
  }

  private var hasNotice: Bool { !countdown.liveElsewhere.isEmpty }

  /// The page's height inside the safe area.
  private static let height: CGFloat = 960

  private var isLargestText: Bool { textSize.isAccessibilitySize }
  private var textWidth: CGFloat { isLargestText ? CountdownPicture.largestTextWidth : CountdownPicture.textWidth }

  private var notice: some View {
    HStack {
      Spacer(minLength: 0)
      WatchLiveNotice(live: countdown.liveElsewhere, showsWords: countdown.notice.isShowing, model: model)
    }
    .padding(.horizontal, StillRow.margin)
    .ignoresSafeArea(.container, edges: .horizontal)
    .focusSection()
    .accessibilitySortPriority(1)
  }

  /// The words stand on the bottom of the page and grow upward, so that the button never moves.
  private var page: some View {
    ScrollView {
      PageHeight(least: Self.height) {
        VStack(alignment: .leading, spacing: 0) {
          heading.frame(maxWidth: textWidth, alignment: .leading)
          CountdownClock(words: countdown.words, detailWidth: textWidth)
            .frame(maxWidth: isLargestText ? textWidth : CountdownPicture.largeWordsWidth, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
          // Below the notice, so that Down leads from its button to this one.
          footing
            .frame(maxWidth: textWidth, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .focusSection()
        }
      }
    }
    .defaultScrollAnchor(.bottom)
    .scrollBounceBehavior(.basedOnSize)
  }

  private var heading: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(countdown.title)
        .typeStyle(.title3)
        .lineLimit(2)
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(Palette.coolWhite)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("countdownName")
      if !isLargestText, let line = countdown.plainLine {
        ViewThatFits(in: .vertical) {
          ForEach([5, 4, 3, 2, 1], id: \.self) { lines in
            Text(line)
              .typeStyle(.callout)
              .lineLimit(lines)
              .accessibilityIdentifier("countdownPlainLine")
          }
        }
        .foregroundStyle(Palette.text(.supporting, increaseContrast: assistive.increaseContrast))
        .padding(.top, 8)
        .padding(.bottom, 24)
      }
    }
  }

  private var footing: some View {
    VStack(alignment: .leading, spacing: 0) {
      ForEach(countdown.promises, id: \.self) { line in
        Text(line)
          .typeStyle(.callout)
          .foregroundStyle(Palette.text(.supporting, increaseContrast: assistive.increaseContrast))
          .accessibilityIdentifier("countdownPromise")
      }
      pictureLine
      Button("Go to Gallery", action: leave)
        .buttonStyle(.capsuleGlass)
        .focused($focus, equals: .gallery)
        .padding(.top, isLargestText ? 24 : 40)
        .accessibilityIdentifier("goToGallery")
      credit
    }
  }

  @ViewBuilder private var pictureLine: some View {
    let lines = countdown.pictureLines
    if !lines.isEmpty {
      CountdownLine(lines: lines, shownID: countdown.shownPicture?.id)
        .typeStyle(.captionSmall)
        .foregroundStyle(Palette.text(.unheard, increaseContrast: assistive.increaseContrast))
        .padding(.top, 16)
        .accessibilityIdentifier("countdownPictureLine")
    }
  }

  /// The empty line keeps the credit's place under a picture that has none.
  private var credit: some View {
    CountdownLine(lines: [(id: "", line: " ")] + countdown.credits, shownID: countdown.shownPicture?.id)
      .typeStyle(.credit)
      .foregroundStyle(Palette.text(.unheard, increaseContrast: assistive.increaseContrast))
      .padding(.top, isLargestText ? 16 : 38)
      .accessibilityIdentifier("countdownCredit")
  }

  private func leave() {
    model.handle(.gallery(focus: .nextLaunch))
  }
}

/// Offers its content the least height, so that the description takes what the other parts leave of it, and stands the
/// content on the bottom. A frame with an ideal height would hide from the scroll view that the content is taller.
private struct PageHeight: Layout {
  let least: CGFloat

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let size = subviews.first?.sizeThatFits(ProposedViewSize(width: proposal.width, height: least)) ?? .zero
    return CGSize(width: size.width, height: max(least, size.height))
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    let offer = ProposedViewSize(width: bounds.width, height: least)
    for view in subviews { view.place(at: CGPoint(x: bounds.minX, y: bounds.maxY), anchor: .bottomLeading, proposal: offer) }
  }
}
