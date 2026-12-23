import AdAstraCore
import UIKit

@MainActor
enum PlayerArtwork {
  static let maxPixelSize = 600

  static func data(at url: URL) async -> Data? {
    await ImageStore.shared.image(at: url, maxPixelSize: maxPixelSize)?.pngData()
  }

  static func address(for video: Video) -> URL? {
    video.images.wide ?? video.images.small
  }
}
