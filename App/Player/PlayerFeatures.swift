@MainActor
enum PlayerFeatures {
  static let all: [any PlayerFeature.Type] = [
    ShortVersion.self,
    StartOffer.self,
    LiveOffer.self,
    GoLiveOffer.self,
    Reconnecting.self,
    ResumePlace.self,
    PlaybackFailure.self,
    MomentsTab.self,
    VideosTab.self,
    MomentsLabel.self,
    HeadsUpOverlay.self,
    MultiviewButton.self,
    MultiviewReturnLabel.self,
  ]
}
