import AdAstraCore

extension AppModel {
  /// Where Back from the screen showing leads. A player or split opened from a split goes where that split came from.
  var currentOrigin: Origin {
    switch screen {
    case .player(_, .multiview), .multiview: multiview?.openedFrom ?? .gallery
    case let .player(_, origin): origin
    case .allVideos: .allVideos
    case .search: .search
    case .launchTogether: .launchTogether
    default: .gallery
    }
  }

  func goBack(to origin: Origin, on videoID: String?) {
    switch origin {
    case .gallery: show(.gallery(focus: videoID.map(GalleryFocus.video)))
    case .allVideos: show(.allVideos(focus: videoID))
    case .search: show(.search(focus: videoID))
    case .launchTogether: show(.launchTogether)
    case .multiview: returnToMultiview()
    }
  }

  func openSearch() {
    searchOrigin = currentOrigin
    show(.search(focus: nil))
  }

  func leaveSearch() {
    if searchOrigin == .allVideos {
      goBack(to: .allVideos, on: LaunchMenus.searchID)
    } else {
      show(.gallery(focus: .search))
    }
  }

  func leaveSplit() {
    guard let multiview else { return show(.gallery(focus: nil)) }
    goBack(to: multiview.openedFrom, on: multiview.openedWith)
  }

  func leavePlayer(_ alert: AppAlert?) {
    guard case let .player(model, origin) = screen else { return }
    let isLent = model.isLent
    goBack(to: origin, on: model.video.id)
    if !isLent { self.alert = alert }
  }
}
