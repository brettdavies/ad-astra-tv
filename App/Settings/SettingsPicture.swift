import AdAstraCore
import SwiftUI
import UIKit

/// A photo in the app itself, so that Settings looks the same without a connection.
struct SettingsPicture: View {
  private nonisolated static let fileName = "SettingsPhoto.jpg"

  nonisolated static let photo = Photo(
    id: "falcon-9-fairing-florida-night-02-2b336b7c", url: Bundle.main.bundleURL.appending(path: fileName),
    credit: "Photo: U.S. Space Force/DeAnna Murano",
    pageURL: URL(
      string: "https://commons.wikimedia.org/wiki/File:Starlink_6-83_Launches_from_Kennedy_Space_Center_(9033064).jpg"
    ),
    changes: "cropped", pictured: "Starlink 6-83 Mission",
    takenMonth: DateComponents(calendar: Calendar(identifier: .gregorian), timeZone: .gmt, year: 2025, month: 5).date
  )

  var body: some View {
    ZStack {
      Palette.restBlack
      Color.clear
        .overlay {
          if let image = UIImage(named: Self.fileName) {
            Image(uiImage: image)
              .resizable()
              .scaledToFill()
              .opacity(0.5)
          }
        }
        .clipped()
      LinearGradient(
        stops: [
          .init(color: Palette.nearBlack.opacity(0.94), location: 0.4),
          .init(color: Palette.nearBlack.opacity(0.6), location: 1),
        ],
        startPoint: .leading, endPoint: .trailing
      )
    }
    .ignoresSafeArea()
    .accessibilityHidden(true)
  }
}
