import AdAstraCore
import SwiftUI
import UIKit

struct CountdownPicture: View {
  enum Look {
    case countdown, settings
  }

  static let pictureSize = 1920
  static let textWidth: CGFloat = 1300

  private static let textEnd = (StillRow.margin + textWidth) / 1920

  /// The least that leaves the small text 4.5:1 over white footage.
  private static let textShade = 0.72

  let video: Video?
  let look: Look
  var isHidden = false
  /// The video whose picture is on screen, which trails `video` while the next picture loads.
  var shown: Binding<Video?> = .constant(nil)

  @State private var image: UIImage?
  private let assistive = AssistiveState.shared

  var body: some View {
    ZStack {
      Palette.restBlack
      Color.clear
        .overlay {
          if let image {
            Image(uiImage: image)
              .resizable()
              .scaledToFill()
              .opacity(look == .settings ? 0.5 : 1)
          }
        }
        .clipped()
      veil
    }
    .opacity(isHidden ? 0 : 1)
    .animation(.easeInOut(duration: assistive.reduceMotion ? ReducedMotion.duration : 1), value: isHidden)
    .ignoresSafeArea()
    .accessibilityHidden(true)
    .task(id: video?.id) { await load() }
  }

  @ViewBuilder private var veil: some View {
    let shade = Palette.nearBlack
    switch look {
    case .countdown:
      ZStack {
        LinearGradient(
          stops: [
            .init(color: shade.opacity(0.9), location: 0), .init(color: shade.opacity(Self.textShade), location: 0.45),
            .init(color: shade.opacity(Self.textShade), location: Self.textEnd),
            .init(color: shade.opacity(0.1), location: 0.92),
          ],
          startPoint: .leading, endPoint: .trailing
        )
        LinearGradient(
          stops: [.init(color: shade.opacity(0.7), location: 0), .init(color: shade.opacity(0), location: 0.5)],
          startPoint: .bottom, endPoint: .top
        )
      }
    case .settings:
      LinearGradient(
        stops: [.init(color: shade.opacity(0.94), location: 0.4), .init(color: shade.opacity(0.6), location: 1)],
        startPoint: .leading, endPoint: .trailing
      )
    }
  }

  private func load() async {
    guard let url = video?.images.wideOrSmall else {
      image = nil
      shown.wrappedValue = nil
      return
    }
    let picture = await ImageStore.shared.image(at: url, maxPixelSize: Self.pictureSize)
    guard !Task.isCancelled else { return }
    image = picture
    shown.wrappedValue = picture == nil ? nil : video
  }
}
