import AdAstraCore

extension AppModel {
  /// A Back that the page on screen has no use for itself.
  func backPressed() {
    switch screen {
    case let .player(model): model.backPressed()
    case .multiview: exitPressedOnSplit()
    default: goBack()
    }
  }

  /// The player hides its own bar.
  var leavesBackToTheSystem: Bool {
    if case let .player(model) = screen { model.playerHandlesBack } else { false }
  }

  /// Leads out of the page on screen, whether the app or the stack itself answered the Back.
  func goBack() {
    noteViewerActed()
    switch screen {
    case .player: leavePlayer(nil)
    case .multiview: leavePictures()
    case let .mission(video): goBack(to: path.dropLast(), on: .video(video.id))
    case .countdown: goBack(to: path.dropLast(), on: .nextLaunch)
    case .settings, .settingsPage, .search: goBack(to: path.dropLast(), on: nil)
    case .allVideos: goBack(to: path.dropLast(), on: .allVideos)
    case let .launchTogether(together):
      goBack(to: path.dropLast(), on: together.mode.landingKind == nil ? .launchTogether : .landTogether)
    case .opening, .trouble, .gallery, .coveredVideo, .coveredPictures: break
    }
  }

  /// The stack takes a page off by itself for a Back that no view hears.
  func stackChanged(to pages: [Page]) {
    if pages.count < path.count { goBack() }
  }

  /// Shows the last of `pages` that still has something to show. `focus` is for a page that never had it. With none, the
  /// stack gives focus back to what had it.
  func goBack(to pages: [Page], on focus: GalleryFocus?) {
    guard let page = pages.last else { return showGallery(on: focus) }
    let rest = Array(pages.dropLast())
    switch page.screen {
    case let .coveredVideo(back) where back.video.isLive && !isStillLive(back.video):
      goBack(to: rest, on: page.keepsPlace ? nil : .video(back.video.id))
    case let .coveredVideo(back):
      open(back.video, options: back.options, over: rest, showsStill: false, keepsPlace: page.keepsPlace)
    case let .coveredPictures(pictures): reopen(pictures, over: rest, keepsPlace: page.keepsPlace)
    case .multiview: returnToMultiview()
    case let .countdown(launchID) where playsItself(launchID, after: focus): goBack(to: rest, on: focus)
    case let .countdown(launchID):
      retirePlayer()
      setPath(pages)
      hold(linkedLaunch: launchID)
    case let .mission(video) where isGone(video):
      goBack(to: rest, on: .video(video.id))
      report(.video(video.id))
    default:
      retirePlayer()
      setPath(pages)
      returnFocus = focus
    }
  }

  /// A countdown plays its own broadcast as soon as that is live, so Back from that one leads past it.
  private func playsItself(_ launchID: String, after focus: GalleryFocus?) -> Bool {
    let own = services.catalog.state.catalog?.videos.filter { $0.launchID == launchID } ?? []
    return own.contains { $0.isLive || focus == .video($0.id) }
  }

  private func isStillLive(_ video: Video) -> Bool {
    services.catalog.state.catalog.map { OpeningRules.isLive(video.id, in: $0, now: services.time.now) } ?? true
  }

  func leaveSplit() {
    let focus = keptPlace ? nil : multiview?.openedWith.map(GalleryFocus.video) ?? .firstStill
    goBack(to: pathUnderVideo, on: focus)
  }

  func splitEnded() {
    let alert = multiview?.endingAlert
    leaveSplit()
    show(alert)
  }

  private static let freshListSeconds: Double = 2

  /// A stream can end before the list says so. So the list is read again first, for the recording or what is live next,
  /// and the alert is dropped if the viewer has moved on.
  func show(_ alert: AppAlert?) {
    guard case .hasEnded = alert else { return self.alert = alert }
    // The video that Back led to is already playing.
    if case .player = screen { return }
    let screens = history.count
    let (catalog, time) = (services.catalog, services.time)
    Task { [weak self] in
      let read = Task { await catalog.refresh() }
      let limit = Task {
        try await time.sleep(for: Self.freshListSeconds)
        read.cancel()
      }
      await read.value
      limit.cancel()
      guard let self, history.count == screens, self.alert == nil else { return }
      self.alert = alert
    }
  }

  /// The still that Back from the player of `video` goes to. None when Back leads to the place the viewer had.
  func focusLeaving(_ video: Video) -> GalleryFocus? { keptPlace ? nil : .video(video.id) }

  func leavePlayer(_ alert: AppAlert?) {
    guard case let .player(model) = screen else { return }
    let isLent = model.isLent
    goBack(to: path.dropLast(), on: focusLeaving(model.video))
    if !isLent, let alert { show(alert) }
  }
}
