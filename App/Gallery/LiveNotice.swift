import AdAstraCore
import SwiftUI

struct LiveNotice: View {
  static let width: CGFloat = 646
  static let largestTextWidth: CGFloat = 790
  private static let nameWidth: CGFloat = 308

  let name: String
  let showsWords: Bool
  let onWatchLive: () -> Void

  @Environment(\.dynamicTypeSize) private var textSize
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
    .frame(maxWidth: textSize.isAccessibilitySize ? Self.largestTextWidth : Self.width, alignment: .trailing)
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

struct WatchLiveNotice: View {
  let live: [Video]
  let showsWords: Bool
  let model: AppModel
  /// Gives focus back to the place the viewer had before the notice. Without it, the stack would choose the notice.
  let onReturn: () -> Void
  @State private var wasPressed = false

  var body: some View {
    if let newest = live.first {
      LiveNotice(name: newest.shortName, showsWords: showsWords) {
        wasPressed = true
        model.watchLive(live)
      }
      .onAppear {
        guard wasPressed else { return }
        wasPressed = false
        onReturn()
      }
    }
  }
}
