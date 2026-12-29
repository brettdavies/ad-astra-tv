import AdAstraCore
import Combine
import SwiftUI

extension View {
  func movesWithTime(services: AppServices, clock: Binding<Int>) -> some View {
    modifier(GalleryClock(services: services, clock: clock))
  }
}

private struct GalleryClock: ViewModifier {
  let services: AppServices
  @Binding var clock: Int

  private static let viewerClockChanges = Publishers.MergeMany([
    NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange),
    NotificationCenter.default.publisher(for: .NSCalendarDayChanged),
    NotificationCenter.default.publisher(for: NSLocale.currentLocaleDidChangeNotification),
  ])

  func body(content: Content) -> some View {
    content
      // The task below stops while another page is over this one.
      .onAppear { clock += 1 }
      .onReceive(Self.viewerClockChanges.receive(on: DispatchQueue.main)) { _ in clock += 1 }
      .task(id: services.catalog.state.catalog?.generatedAt) { await keepTimeMoving() }
  }

  private func keepTimeMoving() async {
    while !Task.isCancelled {
      guard let catalog = services.catalog.state.catalog,
            let wait = GalleryRules.secondsUntilRowChanges(in: catalog, now: services.time.now)
      else { return }
      do { try await services.time.sleep(for: wait) } catch { return }
      clock += 1
    }
  }
}
