import AdAstraCore
import SwiftUI
import UIKit

struct CountdownPicture: View {
  static let pictureSize = 1920
  static let textWidth: CGFloat = 1300

  private static let fadeSeconds: Double = 1
  private static let textEnd = (StillRow.margin + textWidth) / 1920

  /// The least that leaves the small text 4.5:1 over white footage.
  private static let textShade = 0.72

  let picture: CountdownImage?
  /// A new number loads the picture again if it isn't on screen.
  var turn = 0
  /// The one on screen, which trails `picture` while the next one loads.
  var shown: Binding<CountdownImage?> = .constant(nil)
  var onFailure: (CountdownImage) -> Void = { _ in }

  /// The picture on screen, and above it the next one while that fades in.
  @State private var layers: [Layer] = []
  private let assistive = AssistiveState.shared

  private struct Layer: Identifiable {
    let id = UUID()
    let pictureID: String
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
        }
        .clipped()
      veil
    }
    .ignoresSafeArea()
    .accessibilityHidden(true)
    .task(id: "\(turn) \(picture?.id ?? "")") { await load() }
  }

  private var veil: some View {
    let shade = Palette.nearBlack
    return ZStack {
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
      layers.append(Layer(pictureID: picture.id, image: image))
      shown.wrappedValue = picture
    } completion: {
      layers = layers.suffix(1)
    }
  }
}
