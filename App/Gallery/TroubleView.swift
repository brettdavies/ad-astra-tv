import AdAstraCore
import SwiftUI

struct TroubleView: View {
  var model: AppModel?

  var body: some View {
    TroubleNoticeView(
      notice: notice, wantsFocus: model != nil, isCentered: true,
      onTryAgain: model.map { model in { await model.services.tryAgain() } }
    )
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .overlay(alignment: .topTrailing) {
      if let model {
        GearButton { model.handle(.settings) }
          .frame(maxWidth: .infinity, alignment: .trailing)
          .focusSection()
      }
    }
    .background(Palette.nearBlack)
  }

  private var notice: TroubleNotice {
    let fallback = TroubleNotice(title: "Videos aren't available right now.", message: nil)
    guard let model else { return TroubleNotice(title: fallback.title, message: nil, offersTryAgain: false) }
    let services = model.services
    return TroubleRules.notice(for: services.catalog.state, now: services.time.now)
      ?? fallback
  }
}
