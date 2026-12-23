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
}
