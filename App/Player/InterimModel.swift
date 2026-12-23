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
    return PlayerModel(
      video: video,
      player: services.makePlayer(),
      services: services,
      session: PlaybackSession(),
      request: { _ in }
    )
  }
}
