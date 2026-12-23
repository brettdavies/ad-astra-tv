import AdAstraCore
import SwiftUI

struct OpeningView: View {
  var body: some View {
    Palette.nearBlack
      .ignoresSafeArea()
      .focusable()
      .focusEffectDisabled()
      .accessibilityElement()
      .accessibilityLabel("Loading")
  }
}

struct OpeningStill: View {
  static let spinnerAfterSeconds: Double = 2

  let video: Video
  let time: any TimeSource
  @State private var picture: UIImage?
  @State private var showsSpinner = false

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
    .overlay(alignment: .bottomTrailing) {
      if showsSpinner {
        ProgressView()
          .padding(.trailing, 80)
          .padding(.bottom, 60)
      }
    }
    .ignoresSafeArea()
    .focusable()
    .focusEffectDisabled()
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(video.title), loading")
    .task(id: video.id) { await loadPicture() }
    .task(id: video.id) {
      do { try await time.sleep(for: Self.spinnerAfterSeconds) } catch { return }
      showsSpinner = true
    }
  }

  private func loadPicture() async {
    guard let url = video.images.wide else { return }
    picture = await ImageStore.shared.image(at: url, maxPixelSize: 1920)
  }
}
