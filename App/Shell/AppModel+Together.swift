import AdAstraCore
import Foundation

extension AppModel {
  /// The page on screen, or the one under what it started.
  var together: TogetherModel? { path.last(where: \.screen.isTogetherPage)?.screen.together }

  /// A page's model goes with its page.
  func releaseTogether(leaving next: [Page]) {
    let kept = next.compactMap(\.screen.together)
    for open in path.compactMap(\.screen.together) where !kept.contains(where: { $0 === open }) {
      if !open.isForOneVideo { keptChoices[open.mode.landingKind != nil] = (open.mode, open.choices.ids) }
      open.release(store: services.launches)
    }
  }

  func handleTogether(_ request: AppRequest) {
    switch request {
    case .launchTogether: showTogetherPage(.launch)
    case .landTogether: showTogetherPage(keptChoices[true]?.mode ?? .land(.booster))
    case let .launchTogetherWith(video): openTogetherPage(with: video)
    case let .landTogetherWith(video, kind): openTogetherPage(with: video, mode: .land(kind))
    default: break
    }
  }

  /// Opens the page of a mode with its last choices, less those that can't take part any more. It takes the place of one
  /// right under it, whose choices it keeps in the same mode.
  func showTogetherPage(_ mode: TogetherMode) {
    let under = pathUnderVideo
    let open = under.last?.screen.together
    let pages = open == nil ? under : under.dropLast()
    if let open, (open.mode.landingKind == nil) == (mode.landingKind == nil) {
      return show(.launchTogether(open), over: pages)
    }
    var choices = TogetherChoices(keptChoices[mode.landingKind != nil]?.ids ?? [])
    if let catalog = services.catalog.state.catalog { choices.drop(missingFrom: catalog, mode: mode) }
    show(.launchTogether(TogetherModel(mode: mode, choosing: choices.ids)), over: pages)
  }

  var togetherPlan: TogetherPlan? {
    guard let together else { return nil }
    let state = services.catalog.state
    let page = services.togetherPage(
      together.choice, mode: together.mode, at: services.time.now, calendar: .autoupdatingCurrent
    )
    return together.plan(on: page, in: state.catalog, isDimmed: TroubleRules.dimsStills(in: state))
  }

  var togetherApartLine: String? {
    guard togetherPlan?.mode.landingKind == nil else { return nil }
    let files = (togetherPlan?.start ?? []).map { $0.launchID.flatMap { services.launches.launchFile($0) } }
    return TogetherWords.mayBeApart(files: files) ? TogetherWords.apartLine : nil
  }

  func syncTogetherFiles() {
    guard let together, let plan = togetherPlan else { return }
    together.sync(plan, in: services.catalog.state.catalog, store: services.launches)
  }

  /// Opens the page with the video's launch chosen. Back leads to the video, at its place, or to its own page.
  func openTogetherPage(with video: Video, mode: TogetherMode = .launch) {
    let id = listedID(of: video)
    if case let .player(model) = screen {
      guard !model.fromMultiview else { return showTogetherPage(mode) }
      if let open = pathUnderVideo.last?.screen.together { return returnToTogetherPage(open, adding: id, mode: mode) }
    } else if missionVideo == nil { return showTogetherPage(mode) }
    show(.launchTogether(TogetherModel(mode: mode, choosing: [id], isForOneVideo: true)), over: coveredPath())
  }

  private func returnToTogetherPage(_ open: TogetherModel, adding id: String, mode: TogetherMode) {
    var together = open
    if (open.mode.landingKind == nil) != (mode.landingKind == nil) {
      together = TogetherModel(mode: mode, choosing: [id], isForOneVideo: open.isForOneVideo)
    } else {
      if let kind = mode.landingKind, open.mode != mode { open.change(to: kind, in: services.catalog.state.catalog) }
      if !open.choices.ids.contains(id) { open.press(id) }
      open.choosesFocus = true
    }
    show(.launchTogether(together), over: pathUnderVideo.dropLast())
  }

  /// The page lists the newest broadcast of each launch, so that one stands for the video's launch.
  private func listedID(of video: Video) -> String {
    let listed = services.catalog.state.catalog.map { TogetherLibrary.videos(in: $0) } ?? []
    return listed.first { $0.launchID == video.launchID }?.id ?? video.id
  }

  /// Opens what Start plays: the chosen launches, or the ready-made pair. Nothing happens while Start is off.
  func startTogether() {
    guard let together, let plan = togetherPlan, plan.canStart else { return }
    together.hasStarted = true
    together.choosesFocus = true
    handle(.multiview(.together(plan.start, plan.mode)))
    multiview?.turnOnTogetherWhenReady(mode: plan.mode)
  }
}
