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
      CountdownPicture(video: countdown.picture, look: .countdown, turn: countdown.pictureTurn, shown: $countdown.shownPicture)
      VStack(spacing: 0) {
        if hasNotice || !textSize.isAccessibilitySize { notice }
        page
      }
    }
    .defaultFocus($focus, .gallery)
    .onExitCommand(perform: leave)
    .task { countdown.start() }
    .onDisappear { countdown.stop() }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("countdown")
  }

  private var hasNotice: Bool { !countdown.liveElsewhere.isEmpty }

  /// The largest text has room for the line or the notice, not both.
  private var plainLine: String? {
    hasNotice && textSize.isAccessibilitySize ? nil : countdown.plainLine
  }

  private static let noticeBandHeight: CGFloat = 240

  private var notice: some View {
    HStack {
      Spacer(minLength: 0)
      if hasNotice {
        WatchLiveNotice(live: countdown.liveElsewhere, showsWords: countdown.notice.isShowing, model: model)
      }
    }
    .padding(.horizontal, StillRow.margin)
    .frame(height: Self.noticeBandHeight, alignment: .top)
    .ignoresSafeArea(.container, edges: .horizontal)
    .focusSection()
  }

  private var page: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        Text(countdown.title)
          .typeStyle(.title3)
          .lineLimit(2)
          .foregroundStyle(Palette.coolWhite)
          .accessibilityAddTraits(.isHeader)
          .accessibilityIdentifier("countdownName")
        if let line = plainLine {
          Text(line)
            .typeStyle(.callout)
            .lineLimit(2)
            .foregroundStyle(Palette.text(.supporting, increaseContrast: assistive.increaseContrast))
            .padding(.top, 8)
            .padding(.bottom, 24)
            .accessibilityIdentifier("countdownPlainLine")
        }
        CountdownClock(words: countdown.words)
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
          .padding(.top, 40)
          .accessibilityIdentifier("goToGallery")
      }
      .frame(maxWidth: CountdownPicture.textWidth, alignment: .leading)
      .padding(.top, 320 - Self.noticeBandHeight)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .scrollBounceBehavior(.basedOnSize)
    .focusSection()
  }

  /// Every line keeps its place while another one shows, so that a change of picture moves nothing on the page.
  @ViewBuilder private var pictureLine: some View {
    let lines = countdown.pictureLines
    if !lines.isEmpty {
      ZStack(alignment: .topLeading) {
        ForEach(lines, id: \.id) { id, line in
          Text(line).opacity(id == countdown.shownPicture?.id ? 1 : 0)
        }
      }
      .typeStyle(.captionSmall)
      .foregroundStyle(Palette.text(.unheard, increaseContrast: assistive.increaseContrast))
      .padding(.top, 16)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(countdown.shownLine ?? "")
      .accessibilityHidden(countdown.shownLine == nil)
      .accessibilityIdentifier("countdownPictureLine")
    }
  }

  private func leave() {
    model.handle(.gallery(focus: .nextLaunch))
  }
}
