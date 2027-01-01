import AdAstraCore
import SwiftUI
import UIKit

struct GalleryBackdrop: View {
  static let pictureSize = 1920
  static let screen = CGSize(width: 1920, height: 1080)
  /// Puts the picture's middle midway between the top line and the stills.
  static let lift: CGFloat = 190

  let video: Video?
  let textFrame: CGRect

  @State private var shown: Shown?
  @State private var tint = FootageTint.fallback
  private let assistive = AssistiveState.shared

  private struct Shown {
    let id: String
    let image: UIImage
  }

  var body: some View {
    ZStack {
      tint.color
      Color.clear.overlay {
        if let shown {
          Image(uiImage: shown.image)
            .resizable()
            .scaledToFill()
            .offset(y: -Self.lift)
            .id(shown.id)
            .transition(.opacity)
        }
      }
      .clipped()
      GalleryVeil(tint: tint, textFrame: textFrame)
    }
    .ignoresSafeArea()
    .accessibilityHidden(true)
    .task(id: video?.id) { await load() }
  }

  private func load() async {
    guard let video else {
      swap(to: nil, tint: .fallback)
      return
    }
    let wide = video.images.wideOrSmall
    let small = video.images.smallOrWide
    async let picture = loadPicture(wide)
    async let footageTint = loadTint(small)
    let (image, newTint) = await (picture, footageTint)
    guard !Task.isCancelled else { return }
    swap(to: image.map { Shown(id: video.id, image: $0) }, tint: newTint)
  }

  private func loadPicture(_ url: URL?) async -> UIImage? {
    guard let url else { return nil }
    return await ImageStore.shared.image(at: url, maxPixelSize: Self.pictureSize)
  }

  private func loadTint(_ url: URL?) async -> FootageTint {
    guard let url else { return .fallback }
    return await ImageStore.shared.tint(at: url)
  }

  private func swap(to picture: Shown?, tint newTint: FootageTint) {
    withAnimation(.easeInOut(duration: assistive.reduceMotion ? ReducedMotion.duration : 0.55)) {
      shown = picture
      tint = newTint
    }
  }
}

private struct GalleryVeil: View {
  /// The least that leaves supporting text 4.5:1 over white footage.
  private static let textShade = 0.74
  private static let textFade = CGSize(width: 360, height: 170)

  let tint: FootageTint
  let textFrame: CGRect

  var body: some View {
    let color = tint.color
    ZStack {
      LinearGradient(
        stops: [.init(color: color.opacity(0.66), location: 0), .init(color: color.opacity(0), location: 0.19)],
        startPoint: .top, endPoint: .bottom
      )
      LinearGradient(
        stops: [
          // Solid high enough to hide the dials a broadcast draws at the bottom of its picture.
          .init(color: color, location: 0.29),
          .init(color: color.opacity(0.88), location: 0.38),
          .init(color: color.opacity(0.3), location: 0.54), .init(color: color.opacity(0), location: 0.72),
        ],
        startPoint: .bottom, endPoint: .top
      )
      if !textFrame.isEmpty { textShade(color) }
    }
    .animation(.easeInOut(duration: 0.3), value: textFrame)
  }

  /// Full strength behind the text and below it, so that a short line leaves the picture beside it clear.
  private func textShade(_ color: Color) -> some View {
    let screen = GalleryBackdrop.screen
    return LinearGradient(
      stops: Self.fade(color.opacity(Self.textShade), from: textFrame.minY / screen.height, by: -Self.textFade.height / screen.height),
      startPoint: .top, endPoint: .bottom
    )
    .mask {
      LinearGradient(
        stops: Self.fade(.black, from: textFrame.maxX / screen.width, by: Self.textFade.width / screen.width),
        startPoint: .leading, endPoint: .trailing
      )
    }
  }

  /// Eased, because the eye sees a line where an even fade begins.
  private static func fade(_ color: Color, from edge: CGFloat, by length: CGFloat) -> [Gradient.Stop] {
    let stops = [(0, 1), (0.25, 0.84), (0.5, 0.5), (0.75, 0.16), (1, 0)].map { place, strength in
      Gradient.Stop(color: color.opacity(strength), location: min(1, max(0, edge + place * length)))
    }
    return length < 0 ? stops.reversed() : stops
  }
}
