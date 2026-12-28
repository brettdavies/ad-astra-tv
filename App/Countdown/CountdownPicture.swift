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
  /// A new number loads the picture again if it isn't on screen.
  var turn = 0
  /// The video whose picture is on screen, which trails `video` while the next picture loads.
  var shown: Binding<Video?> = .constant(nil)

  /// The picture on screen, and above it the next one while that fades in.
  @State private var layers: [Layer] = []
  private let assistive = AssistiveState.shared

  private struct Layer: Identifiable {
    let id = UUID()
    let videoID: String
    let image: UIImage
  }

  var body: some View {
    ZStack {
      Palette.restBlack
      Color.clear
        .overlay {
          ForEach(layers) { layer in
            Color.clear
              .overlay { Image(uiImage: layer.image).resizable().scaledToFill() }
              .transition(.asymmetric(insertion: .opacity, removal: .identity))
          }
          .opacity(look == .settings ? 0.5 : 1)
        }
        .clipped()
      veil
    }
    .ignoresSafeArea()
    .accessibilityHidden(true)
    .task(id: "\(turn) \(video?.id ?? "")") { await load() }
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
    guard let video, let url = video.images.wideOrSmall else {
      layers = []
      shown.wrappedValue = nil
      return
    }
    guard layers.last?.videoID != video.id,
          let image = await ImageStore.shared.image(at: url, maxPixelSize: Self.pictureSize), !Task.isCancelled
    else { return }
    let fade = Animation.easeInOut(duration: assistive.reduceMotion ? ReducedMotion.duration : 1)
    withAnimation(layers.isEmpty ? nil : fade) {
      layers.append(Layer(videoID: video.id, image: image))
      shown.wrappedValue = video
    } completion: {
      layers = layers.suffix(1)
    }
  }
}
