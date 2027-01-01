import AdAstraCore
import SwiftUI
import UIKit

struct CountdownPicture: View {
  static let pictureSize = 1920
  static let textWidth: CGFloat = 700
  /// Large words need less contrast, so they may run on into the edge of the shade.
  static let largeWordsWidth: CGFloat = 780
  static let largestTextWidth: CGFloat = 900

  private static let fadeSeconds: Double = 1

  /// The least that leaves the small text 4.5:1 over white footage.
  private static let textShade = 0.73

  /// How the shade ends, in points past the end of the text.
  private static let edge: [(past: CGFloat, opacity: Double)] = [
    (0, textShade), (100, 0.62), (200, 0.46), (320, 0.28), (440, 0.14), (540, 0.05), (640, 0),
  ]

  let picture: CountdownImage?
  /// A new number loads the picture again if it isn't on screen.
  var turn = 0
  /// The width of the words the shade stands behind, if not the usual one.
  var textWidth: CGFloat?
  /// The one on screen, which trails `picture` while the next one loads.
  var shown: Binding<CountdownImage?> = .constant(nil)
  var onFailure: (CountdownImage) -> Void = { _ in }

  /// The picture on screen, and above it the next one while that fades in.
  @State private var layers: [Layer] = []
  @Environment(\.dynamicTypeSize) private var textSize
  private let assistive = AssistiveState.shared

  private struct Layer: Identifiable {
    let id = UUID()
    let pictureID: String
    let image: UIImage
    let isPhoto: Bool
  }

  var body: some View {
    ZStack {
      Palette.restBlack
      Color.clear
        .overlay {
          ForEach(layers) { layer in
            Color.clear
              .overlay { Image(uiImage: layer.image).resizable().scaledToFill() }
              .overlay { if !layer.isPhoto { stillShade } }
              .transition(.asymmetric(insertion: .opacity, removal: .identity))
          }
        }
        .clipped()
      veil
    }
    .ignoresSafeArea()
    .accessibilityHidden(true)
    .task(id: "\(turn) \(picture?.id ?? "")") { await load() }
  }

  private var veil: some View {
    let end = StillRow.margin + (textWidth ?? (textSize.isAccessibilitySize ? Self.largestTextWidth : Self.textWidth))
    let edge = Self.edge.map { Gradient.Stop(color: Palette.nearBlack.opacity($0.opacity), location: (end + $0.past) / 1920) }
    return LinearGradient(
      stops: [.init(color: Palette.nearBlack.opacity(0.86), location: 0)] + edge, startPoint: .leading, endPoint: .trailing
    )
  }

  /// Quiets the dials and the clock that a broadcast draws at the bottom of its own picture.
  private var stillShade: some View {
    LinearGradient(
      stops: [.init(color: Palette.nearBlack.opacity(0.7), location: 0), .init(color: Palette.nearBlack.opacity(0), location: 0.5)],
      startPoint: .bottom, endPoint: .top
    )
  }

  private func load() async {
    guard let picture, let url = picture.url else {
      layers = []
      shown.wrappedValue = nil
      return
    }
    guard layers.last?.pictureID != picture.id else { return }
    // A decoded picture is large, so the next one waits until the fade has let go of the one before.
    if layers.count > 1 { try? await Task.sleep(for: .seconds(Self.fadeSeconds)) }
    let image = await ImageStore.shared.image(at: url, maxPixelSize: Self.pictureSize)
    guard !Task.isCancelled else { return }
    guard let image else { return onFailure(picture) }
    let fade = Animation.easeInOut(duration: assistive.reduceMotion ? ReducedMotion.duration : Self.fadeSeconds)
    withAnimation(layers.isEmpty ? nil : fade) {
      layers.append(Layer(pictureID: picture.id, image: image, isPhoto: picture.isPhoto))
      shown.wrappedValue = picture
    } completion: {
      layers = layers.suffix(1)
    }
  }
}
