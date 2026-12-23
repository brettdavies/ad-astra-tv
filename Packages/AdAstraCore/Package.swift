// swift-tools-version: 6.2
import PackageDescription

let strict: [SwiftSetting] = [.treatAllWarnings(as: .error)]

let package = Package(
  name: "AdAstraCore",
  platforms: [.tvOS(.v26), .macOS(.v26)],
  products: [
    .library(name: "AdAstraCore", targets: ["AdAstraCore"]),
    .library(name: "AdAstraTestSupport", targets: ["AdAstraTestSupport"]),
  ],
  targets: [
    .target(
      name: "AdAstraCore",
      resources: [.copy("Resources/Sample")],
      swiftSettings: strict
    ),
    .target(name: "AdAstraTestSupport", dependencies: ["AdAstraCore"], swiftSettings: strict),
    .testTarget(
      name: "AdAstraCoreTests",
      dependencies: ["AdAstraCore", "AdAstraTestSupport"],
      resources: [.copy("Catalog/Fixtures")],
      swiftSettings: strict
    ),
  ],
  swiftLanguageModes: [.v6]
)
