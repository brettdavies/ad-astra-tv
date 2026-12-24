import AdAstraCore
import Foundation

extension AppServices {
  func galleryRow(at now: Date) -> [Video] {
    guard let catalog = catalog.state.catalog else { return [] }
    return GalleryRules.row(in: catalog, filters: preferences.filters, now: now)
  }

  func fullList(at now: Date) -> [Video] {
    guard let catalog = catalog.state.catalog else { return [] }
    return VideoList.videos(in: catalog, filters: preferences.filters, now: now)
  }

  func launchPage(_ choice: LaunchChoice, at now: Date, calendar: Calendar) -> LaunchPage {
    let shown = catalog.state.catalog ?? Catalog(generatedAt: now, refreshSeconds: 60, videos: [], launches: [])
    return LaunchNarrowing.page(in: shown, filters: preferences.filters, choice: choice, now: now, calendar: calendar)
  }
}
