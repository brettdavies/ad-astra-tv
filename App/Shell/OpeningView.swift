import AdAstraCore
import SwiftUI

struct OpeningView: View {
  let time: any TimeSource

  var body: some View {
    Palette.nearBlack
      .modifier(LateSpinner(id: "", time: time))
      .ignoresSafeArea()
      .focusable()
      .focusEffectDisabled()
      .accessibilityElement()
      .accessibilityLabel("Loading")
  }
}

private struct LateSpinner: ViewModifier {
  static let afterSeconds: Double = 2

  let id: String
  let time: any TimeSource
  @State private var isShowing = false

  func body(content: Content) -> some View {
    content
      .overlay(alignment: .bottomTrailing) {
        if isShowing {
          ProgressView()
            .padding(.trailing, 80)
            .padding(.bottom, 60)
        }
      }
      .task(id: id) {
        do { try await time.sleep(for: Self.afterSeconds) } catch { return }
        isShowing = true
      }
  }
}

struct OpeningStill: View {
  let video: Video
  let time: any TimeSource
  @State private var picture: UIImage?

  var body: some View {
    ZStack(alignment: .bottomLeading) {
      Palette.nearBlack
      if let picture {
        Image(uiImage: picture)
          .resizable()
          .scaledToFill()
      }
      LinearGradient(colors: [.clear, Palette.nearBlack.opacity(0.8)], startPoint: .center, endPoint: .bottom)
      Text(video.title)
        .typeStyle(.title2)
        .lineLimit(2)
        .foregroundStyle(Palette.coolWhite)
        .padding(.leading, 80)
        .padding(.bottom, 60)
        .padding(.trailing, 240)
    }
    .modifier(LateSpinner(id: video.id, time: time))
    .ignoresSafeArea()
    .focusable()
    .focusEffectDisabled()
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(video.title), loading")
    .task(id: video.id) { await loadPicture() }
  }

  private func loadPicture() async {
    guard let url = video.images.wide else { return }
    picture = await ImageStore.shared.image(at: url, maxPixelSize: 1920)
  }
}
