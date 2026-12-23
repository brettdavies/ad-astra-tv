@MainActor
enum PlayerFeatures {
  static let all: [any PlayerFeature.Type] = [
    LiveOffer.self,
    GoLiveOffer.self,
    Reconnecting.self,
    ResumePlace.self,
    PlaybackFailure.self,
    MomentsTab.self,
    VideosTab.self,
    HeadsUpOverlay.self,
    ShortVersion.self,
    MultiviewButton.self,
  ]
}
