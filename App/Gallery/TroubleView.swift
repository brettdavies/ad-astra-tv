import AdAstraCore
import SwiftUI

struct TroubleView: View {
  var model: AppModel?

  var body: some View {
    TroubleNoticeView(
      notice: notice, wantsFocus: model != nil, isCentered: true,
      onButton: model.map { model in { await model.services.perform($0) } }
    )
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Palette.nearBlack)
  }

  private var notice: TroubleNotice {
    let fallback = TroubleNotice(title: "Videos aren't available right now.", message: nil, button: .tryAgain)
    guard let model else { return TroubleNotice(title: fallback.title, message: nil, button: nil) }
    let services = model.services
    return TroubleRules.notice(for: services.catalog.state, filters: VideoFilters(), now: services.time.now)
      ?? fallback
  }
}
