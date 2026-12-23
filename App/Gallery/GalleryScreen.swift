import AdAstraCore
import SwiftUI

struct GalleryScreen: View {
  let model: AppModel
  let focus: GalleryFocus?
  @FocusState private var focused: String?

  private var focusedID: String? {
    if case let .video(id) = focus { id } else { nil }
  }

  private var videos: [Video] {
    guard let catalog = model.services.catalog.state.catalog else { return [] }
    return VideoList.videos(in: catalog, filters: model.services.preferences.filters, now: model.services.time.now)
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 24) {
        ForEach(videos) { video in
          Button { model.handle(.watch(video, WatchOptions())) } label: { Text(video.title) }
            .accessibilityIdentifier(video.id)
            .focused($focused, equals: video.id)
        }
      }
      .padding(80)
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("gallery")
    .defaultFocus($focused, focusedID)
  }
}
