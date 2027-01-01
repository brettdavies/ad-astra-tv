import AdAstraCore
import SwiftUI

private struct LiveNotice: View {
  private static let nameWidth: CGFloat = 308

  let name: String
  let showsWords: Bool
  let onWatchLive: () -> Void

  @Environment(\.dynamicTypeSize) private var textSize
  @Environment(\.noticeCover) private var cover
  private let assistive = AssistiveState.shared

  var body: some View {
    HStack(spacing: 32) {
      if showsWords { words }
      Button(action: onWatchLive) {
        HStack(spacing: 14) {
          Image(systemName: "dot.radiowaves.left.and.right")
          Text("Watch Live")
        }
      }
      .buttonStyle(.capsuleGlass)
      .accessibilityLabel("Watch Live, \(name)")
      .accessibilityIdentifier("watchLive")
    }
    .padding(showsWords ? 14 : 0)
    .background {
      if showsWords { Color.clear.glassSurface(in: Capsule()) }
    }
    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { cover?.notice = $0 }
    .onAppear { cover?.showsNotice = true }
    .onDisappear { cover?.showsNotice = false }
    .frame(maxWidth: textSize.isAccessibilitySize ? WatchLiveNotice.largestTextWidth : WatchLiveNotice.width, alignment: .trailing)
    .animation(.easeOut(duration: assistive.reduceMotion ? ReducedMotion.duration : 0.4), value: showsWords)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("liveNotice")
  }

  private var words: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(name)
        .typeStyle(.callout)
        .lineLimit(1)
        .truncationMode(.tail)
      Text("Live now")
        .typeStyle(.captionSmall)
        .lineLimit(1)
    }
    .foregroundStyle(Palette.text(.primary, increaseContrast: assistive.increaseContrast))
    .frame(maxWidth: Self.nameWidth, alignment: .leading)
    .padding(.leading, 22)
    .accessibilityElement(children: .combine)
    .transition(.opacity)
  }
}

/// The livestreams that a page offers with Watch Live. Only `AppServices` can fill it, so no page can skip its rule.
struct OfferedLive: Equatable {
  static let none = OfferedLive(videos: [])

  let videos: [Video]
  var isEmpty: Bool { videos.isEmpty }

  fileprivate init(videos: [Video]) { self.videos = videos }
}

extension AppServices {
  /// The saved list still names livestreams when the connection is gone, and none of them can play.
  func offered(_ live: [Video]) -> OfferedLive {
    TroubleRules.dimsStills(in: catalog.state) ? .none : OfferedLive(videos: live)
  }

  func offeredLive(at now: Date, where isWanted: (Video) -> Bool = { _ in true }) -> OfferedLive {
    offered(catalog.state.catalog.map { OpeningRules.liveVideos(in: $0, now: now).filter(isWanted) } ?? [])
  }
}

struct WatchLiveNotice: View {
  static let width: CGFloat = 646
  static let largestTextWidth: CGFloat = 790

  let live: OfferedLive
  let showsWords: Bool
  let model: AppModel
  private let returnFocus: () -> Void
  @State private var isLeaving = false

  /// `place` is where the viewer was on the page before the notice, and `focus` is what the page keeps that in.
  init<Place: Hashable>(
    live: OfferedLive, showsWords: Bool, model: AppModel, returnsTo place: Place?, in focus: FocusState<Place?>.Binding
  ) {
    self.live = live
    self.showsWords = showsWords
    self.model = model
    returnFocus = { focus.wrappedValue = place }
  }

  var body: some View {
    if let newest = live.videos.first {
      LiveNotice(name: newest.shortName, showsWords: showsWords, onWatchLive: watch)
        .watchLivePlayPause(model.screen.isTogetherPage ? .onTogetherPage : .onPage, select: watch)
        // On Back, the stack gives focus to what had it when the livestream opened, after every `onAppear` of the page.
        // So focus goes to the viewer's place first. The update that calls this moves it, and the main queue comes next.
        .onChange(of: isLeaving) { _, leaves in
          guard leaves else { return }
          DispatchQueue.main.async {
            isLeaving = false
            model.watchLive(live)
          }
        }
    }
  }

  private func watch() {
    returnFocus()
    isLeaving = true
  }
}
