import SwiftUI

enum HelpText {
  struct Line: Identifiable {
    let symbol: String
    let words: String

    var id: String { words }
  }

  static let title = "Help"

  static let lines = [
    Line(symbol: "play.rectangle", words: "Select a video to see its page. Press Play/Pause to start it at once."),
    Line(
      symbol: "clock",
      words: "When a launch goes live, it starts automatically as you open the app. Leave Next Launch open to wait for one."
    ),
    Line(symbol: RemoteLabel.controls.symbol, words: "While a launch plays, press Down to see its Moments. Select one to go there."),
    Line(
      symbol: "forward.fill",
      words: "Catch Up plays the key moments so far, then joins the livestream. "
        + "Short Version plays only the key moments of a past launch."
    ),
    Line(
      symbol: "arrow.left.and.right",
      words: "In Catch Up and the Short Version, press the left or right edge of the remote to change parts."
    ),
    Line(symbol: "speaker.wave.2.fill", words: "In Multiview, move to a picture to hear it. Select it to fill the screen."),
    Line(
      symbol: RemoteLabel.controls.symbol,
      words: "Press Down from the bottom of Multiview to add or remove a picture, or to make one of three large."
    ),
    Line(symbol: "playpause.fill", words: "On Launch Together and Land Together, press Play/Pause to start."),
  ]
}

/// One focus item, so that Back is heard, Right reaches the live notice, and VoiceOver reads every line.
struct HelpPage: View {
  static let width: CGFloat = 1300
  static let largestTextWidth: CGFloat = 1760

  let focus: FocusState<SettingsPage?>.Binding
  @ScaledMetric(relativeTo: .callout) private var symbolWidth: CGFloat = 56
  @Environment(\.dynamicTypeSize) private var textSize

  var body: some View {
    let isLarge = textSize.isAccessibilitySize
    VStack(alignment: .leading, spacing: isLarge ? 2 : 36) {
      Text(HelpText.title)
        .typeStyle(.title1)
        .accessibilityAddTraits(.isHeader)
        .padding(.bottom, isLarge ? -12 : 0)
      ForEach(HelpText.lines) { line in
        HStack(alignment: .firstTextBaseline, spacing: isLarge ? 14 : 28) {
          Image(systemName: line.symbol)
            .frame(width: isLarge ? symbolWidth - 16 : symbolWidth)
            .accessibilityHidden(true)
          Text(line.words).fixedSize(horizontal: false, vertical: true)
        }
        .typeStyle(.callout)
      }
    }
    .foregroundStyle(Palette.coolWhite)
    .frame(
      maxWidth: isLarge ? Self.largestTextWidth : Self.width, maxHeight: .infinity,
      alignment: .topLeading
    )
    .padding(.leading, StillRow.margin)
    .padding(.top, 60)
    .padding(.bottom, isLarge ? 32 : 60)
    .ignoresSafeArea()
    .accessibilityElement(children: .combine)
    .focusable()
    .focused(focus, equals: .help)
    .onAppear { focus.wrappedValue = .help }
    .accessibilityIdentifier("helpPage")
  }
}
