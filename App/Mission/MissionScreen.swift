import AdAstraCore
import SwiftUI

struct MissionScreen: View {
  static let largestTextWidth: CGFloat = 1200
  /// The page's height inside the safe area.
  private static let height: CGFloat = 960
  private static let margin: CGFloat = 60

  let model: AppModel
  let opened: Video
  @State private var shownPicture: CountdownImage?
  @State private var failedPhoto: String?
  @State private var words: NoticeWords
  @State private var factsRunOffTheScreen = false
  @State private var clock = 0
  @State private var lastButton = MissionButton.first
  @FocusState private var focus: MissionButton?
  @Environment(\.dynamicTypeSize) private var textSize

  init(model: AppModel, opened: Video) {
    self.model = model
    self.opened = opened
    _words = State(initialValue: NoticeWords(time: model.services.time))
  }

  private var services: AppServices { model.services }
  private var isLargestText: Bool { textSize.isAccessibilitySize }
  private var video: Video { services.listed(opened) }
  private var launch: LaunchEntry? { services.catalog.state.catalog?.launches.first { $0.id == video.launchID } }
  private var details: MissionDetails? { video.launchID.flatMap { services.launches.launchFile($0)?.mission } }

  private var now: Date {
    _ = clock
    return services.time.now
  }

  private var photo: Photo? {
    details?.photoID.flatMap(services.catalog.photos.photo).flatMap { $0.id == failedPhoto ? nil : $0 }
  }

  private var picture: CountdownImage? {
    if let photo { return .photo(photo) }
    return video.images.wideOrSmall == nil ? nil : .still(video)
  }

  var body: some View {
    let live = services.offeredLive(at: now)
    ZStack {
      CountdownPicture(
        picture: picture, textWidth: isLargestText ? Self.largestTextWidth : nil, shown: $shownPicture,
        onFailure: { if $0.isPhoto { failedPhoto = $0.id } }
      )
      if isLargestText { largestTextPage } else { page }
    }
    .overlay(alignment: .top) {
      if !live.isEmpty { notice(live) }
    }
    .defaultFocus($focus, .first)
    // Focus was in the Multiview menu when that opened a page, and the stack gives it back only to a button.
    .onAppear { focus = lastButton.ifShown(in: row) }
    .onChange(of: focus) { _, new in
      if let new { lastButton = new }
    }
    .remoteButtons(MissionSituation.control) { act in
      switch act {
      case .pressesFirstButton: model.press(.first)
      }
    }
    .feedsLiveNotice(words, services: services, hasLive: !live.isEmpty)
    .movesWithTime(services: services, clock: $clock)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("mission")
  }

  private func notice(_ live: OfferedLive) -> some View {
    HStack {
      Spacer(minLength: 0)
      WatchLiveNotice(live: live, showsWords: words.isShowing, model: model, returnsTo: lastButton.ifShown(in: row), in: $focus)
    }
    .padding(.horizontal, StillRow.margin)
    .ignoresSafeArea(.container, edges: .horizontal)
    .focusSection()
    .accessibilitySortPriority(1)
  }

  /// The words stand on the bottom of the page and grow upward, so that the buttons never move.
  private var page: some View {
    ScrollView {
      PageHeight(least: Self.height) {
        VStack(alignment: .leading, spacing: 0) {
          MissionWords(video: video, placeSeconds: placeSeconds, facts: facts, now: services.time.now)
          buttons.padding(.top, 36)
          MissionCredit(photo: photo, launch: launch, shownID: shownPicture?.id).padding(.top, 20)
        }
      }
    }
    .defaultScrollAnchor(.bottom)
    .scrollBounceBehavior(.basedOnSize)
  }

  private var largestTextPage: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        MissionHeading(video: video, placeSeconds: placeSeconds, titleScale: .display, now: services.time.now)
        buttons.padding(.top, 36)
        if !facts.isEmpty {
          VStack(alignment: .leading, spacing: 0) {
            MissionFactList(facts: facts)
            // The blank lines that hold the other page's buttons still would count as words off the screen.
            let credit = MissionCredit(photo: photo, launch: launch, shownID: shownPicture?.id)
            if credit.hasWords { credit.padding(.top, 20) }
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.top, 48)
          .accessibilityElement(children: .contain)
          .focusable(factsRunOffTheScreen)
          .accessibilityIdentifier("missionFacts")
        }
      }
      // The words start one margin down, and may run into the other.
      .onGeometryChange(for: Bool.self) { $0.size.height > Self.height + Self.margin } action: { factsRunOffTheScreen = $0 }
    }
    .scrollBounceBehavior(.basedOnSize)
  }

  private var facts: [MissionFact] { MissionFacts.list(launch: launch, details: details) }
  private var placeSeconds: Double? { services.savedPlaces.place(for: video.id) }

  private var reel: ClipReel? { video.launchID.flatMap { ShortVersionOffer.reel(of: $0, in: services) } }
  private var row: [MissionButton] { MissionButton.row(hasPlace: placeSeconds != nil, hasShortVersion: reel != nil) }

  private var buttons: some View {
    MissionButtons(
      row: row, hasPlace: placeSeconds != nil,
      shortVersion: reel.map { ShortVersionCard(reel: $0, isLive: false, isRunning: false) },
      modes: JoinableMode.all(for: video, in: services.catalog.state.catalog), focus: $focus,
      press: { model.press($0) }, join: { model.press($0) }
    )
    .frame(maxWidth: .infinity, alignment: .leading)
    // Down from the notice and Up from the facts lead to the button that had focus.
    .focusSection()
    .defaultFocus($focus, lastButton.ifShown(in: row), priority: .userInitiated)
  }
}
