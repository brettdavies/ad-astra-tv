#if DEBUG
import SwiftUI
import UIKit

struct StylePreview: View {
  static let space = "preview"
  static var isRequested: Bool { UserDefaults.standard.string(forKey: "AATPreview") == "styles" }

  private static let longTitle = String(String(repeating: "A very long title ", count: 8).prefix(80))
  private static let brokenPicture = URL(string: "https://pictures.invalid/missing.jpg")

  private let assistive = AssistiveState.shared
  private let samplePicture = PreviewPicture.url
  @State private var idleDisabled = UIApplication.shared.isIdleTimerDisabled
  @State private var tint = FootageTint.fallback

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 32) {
        HStack(alignment: .top, spacing: 120) {
          typeSamples
          status
        }
        cards
        VStack(alignment: .leading, spacing: 24) {
          wakeRow
          fittedButton
        }
      }
      .padding(.horizontal, 80)
      .padding(.vertical, 60)
      .foregroundStyle(Palette.coolWhite)
      .coordinateSpace(name: Self.space)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Palette.nearBlack.ignoresSafeArea())
    .overlayPreferenceValue(FrameKey.self) { FrameReadouts(frames: $0) }
    .overlay(alignment: .topTrailing) {
      GlassSamples()
        .padding(.top, 60)
        .padding(.trailing, 80)
    }
    .task { tint = await ImageStore.shared.tint(at: samplePicture) }
  }

  private var typeSamples: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("Display 96").typeStyle(.display).reportFrame("display")
      Text("Headline 38").typeStyle(.headline)
      Text("Callout 31").typeStyle(.callout)
      Text("Caption 29").typeStyle(.caption).reportFrame("caption")
      Text("Body 29").typeStyle(.body)
      Text("Small 25").typeStyle(.small)
      Text("LIVE badge").typeStyle(.label)
    }
  }

  private var cards: some View {
    HStack(alignment: .top, spacing: 40) {
      StillCard(title: "Picture and progress", caption: "Video", pictureURL: samplePicture, isLive: false, progress: 0.4)
      StillCard(title: "Badge", caption: "Started 1:52 PM", pictureURL: samplePicture, isLive: true, progress: nil)
      StillCard(
        title: "A title for a card whose picture address cannot be reached",
        caption: "Video",
        pictureURL: Self.brokenPicture,
        isLive: false,
        progress: nil
      )
      .accessibilityIdentifier("card.broken")
      .reportFrame("card.broken")
      StillCard(title: "No picture address", caption: "Video", pictureURL: nil, isLive: false, progress: nil)
    }
  }

  private var wakeRow: some View {
    HStack(spacing: GlassMetrics.buttonSpacing) {
      wakeButton("Add A", id: "addA") { WakeLock.shared.add("a") }
      wakeButton("Add B", id: "addB") { WakeLock.shared.add("b") }
      wakeButton("Remove A", id: "removeA") { WakeLock.shared.remove("a") }
      wakeButton("Remove B", id: "removeB") { WakeLock.shared.remove("b") }
    }
    .focusSection()
  }

  private func wakeButton(_ label: String, id: String, action: @escaping () -> Void) -> some View {
    Button {
      action()
      idleDisabled = UIApplication.shared.isIdleTimerDisabled
    } label: {
      Text(label)
    }
    .buttonStyle(.capsuleGlass)
    .accessibilityIdentifier("wake.\(id)")
    .reportFrame("button.\(id)")
  }

  private var fittedButton: some View {
    Button {} label: {
      FittedTitle(Self.longTitle, limit: GlassMetrics.contentWidth(buttonWidth: 620)) {
        Text("2:02 PM").typeStyle(.caption).reportFrame("fitted.time")
      }
      .reportFrame("fitted")
    }
    .buttonStyle(.capsuleGlass)
    .reportFrame("button.fitted")
  }

  private var status: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(verbatim: "isIdleTimerDisabled: \(idleDisabled)")
        .accessibilityIdentifier("idleTimerDisabled")
      Text(verbatim: "holdsTimers: \(assistive.holdsTimers)")
        .accessibilityIdentifier("holdsTimers")
      Text("2:02 PM").typeStyle(.caption).reportFrame("time.reference")
      Text("Ag").typeStyle(.body).reportFrame("line.reference")
      RoundedRectangle(cornerRadius: 8)
        .fill(tint.color)
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Palette.coolWhite.opacity(0.4), lineWidth: 2) }
        .frame(width: 160, height: 40)
        .accessibilityHidden(true)
    }
    .typeStyle(.small)
  }
}

@MainActor
private enum PreviewPicture {
  static let url: URL = {
    let url = FileManager.default.temporaryDirectory.appending(path: "style-preview.png")
    let size = CGSize(width: 640, height: 360)
    let image = UIGraphicsImageRenderer(size: size).image { context in
      UIColor(red: 0.10, green: 0.30, blue: 0.60, alpha: 1).setFill()
      context.fill(CGRect(origin: .zero, size: size))
      UIColor(red: 0.85, green: 0.75, blue: 0.55, alpha: 1).setFill()
      context.fill(CGRect(x: 0, y: 240, width: size.width, height: 120))
    }
    try? image.pngData()?.write(to: url)
    return url
  }()
}
#endif
