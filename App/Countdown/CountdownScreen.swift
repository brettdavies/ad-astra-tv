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
      CountdownPicture(video: countdown.picture, look: .countdown, isHidden: countdown.isResting)
      if countdown.isResting {
        RestingClock(
          title: countdown.title, words: countdown.words, liveLine: liveLine, spot: countdown.spot,
          onWake: countdown.wakeFromRest, onLeave: leave
        )
      } else {
        awake
        notice
      }
    }
    .defaultFocus($focus, .gallery)
    .background(PressObserver { countdown.pressedWhileAwake() })
    .task { countdown.start() }
    .onDisappear { countdown.stop() }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("countdown")
  }

  private var liveLine: String? {
    countdown.liveElsewhere.first.map { "\($0.shortTitle ?? $0.title) is live." }
  }

  @ViewBuilder private var notice: some View {
    if let newest = countdown.liveElsewhere.first {
      HStack {
        Spacer(minLength: 0)
        LiveNotice(name: newest.shortTitle ?? newest.title, showsWords: countdown.notice.isShowing) {
          if let request = AppRequest.watchLive(countdown.liveElsewhere) { model.handle(request) }
        }
      }
      .padding(.horizontal, StillRow.margin)
      .padding(.top, 60)
      .focusSection()
      .frame(maxHeight: .infinity, alignment: .top)
    }
  }

  private var awake: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        Text(countdown.title)
          .typeStyle(.title3)
          .lineLimit(2)
          .foregroundStyle(Palette.coolWhite)
          .accessibilityAddTraits(.isHeader)
          .accessibilityIdentifier("countdownName")
        CountdownClock(words: countdown.words, isResting: false)
        ForEach(countdown.promises, id: \.self) { line in
          Text(line)
            .typeStyle(.callout)
            .foregroundStyle(Palette.text(.supporting, increaseContrast: assistive.increaseContrast))
            .accessibilityIdentifier("countdownPromise")
        }
        Button("Go to Gallery", action: leave)
          .buttonStyle(.capsuleGlass)
          .focused($focus, equals: .gallery)
          .padding(.top, 40)
          .accessibilityIdentifier("goToGallery")
      }
      .frame(maxWidth: 1300, alignment: .leading)
      .padding(.leading, StillRow.margin)
      .padding(.top, 320)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .scrollBounceBehavior(.basedOnSize)
    .onExitCommand(perform: leave)
  }

  private func leave() {
    model.handle(.gallery(focus: .nextLaunch))
  }
}
