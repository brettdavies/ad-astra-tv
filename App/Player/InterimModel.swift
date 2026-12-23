import AdAstraCore
import Foundation

@MainActor
enum InterimModel {
  static let sampleStream = URL(
    string: "https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_fmp4/master.m3u8"
  )!

  static func make() -> PlayerModel? {
    guard let services = try? AppServices.live() else { return nil }
    let video = Video(
      id: "sample",
      kind: .postedVideo,
      title: "Sample video",
      description: "A short sample stream.",
      date: Date(timeIntervalSince1970: 1_700_000_000),
      streamURL: sampleStream
    )
    var features = PlayerFeatures.all
    #if DEBUG
    if TestCover.isRequested { features.append(TestCover.self) }
    if TestActions.isRequested { features.append(TestActions.self) }
    #endif
    return PlayerModel(
      video: video,
      player: services.makePlayer(),
      services: services,
      session: PlaybackSession(),
      featureTypes: features,
      request: { _ in }
    )
  }
}
