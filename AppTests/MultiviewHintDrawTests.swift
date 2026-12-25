import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import SwiftUI
import XCTest

@MainActor
final class MultiviewHintDrawTests: XCTestCase {
  private let strip: CGFloat = 34
  private var rigs: [AnyObject] = []

  private func ink(of model: MultiviewModel) throws -> CGRect? {
    let view = ZStack(alignment: .topLeading) {
      Color.black
      ControlsHint(multiview: model, strip: strip)
    }
    .frame(width: 1920, height: 1080, alignment: .topLeading)
    let renderer = ImageRenderer(content: view)
    renderer.scale = 1
    let image = try XCTUnwrap(renderer.cgImage)
    let (width, height) = (image.width, image.height)
    var pixels = [UInt8](repeating: 0, count: width * height * 4)
    try pixels.withUnsafeMutableBytes { bytes in
      let context = try XCTUnwrap(CGContext(
        data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
      ))
      context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    }
    var box = CGRect.null
    for y in 0 ..< height {
      for x in 0 ..< width where pixels[(y * width + x) * 4] > 100 {
        box = box.union(CGRect(x: x, y: y, width: 1, height: 1))
      }
    }
    return box.isNull ? nil : box
  }

  private func place(pictures: Int, mode: TogetherMode?) -> CGRect {
    let avoiding = mode.map { [TogetherRules.clockFrame(forPictures: pictures, strip: strip, mode: $0)] } ?? []
    let rect = TileLayout.hint(forPictures: pictures, strip: strip, clockOn: mode != nil, avoiding: avoiding)
    return CGRect(x: rect.x, y: rect.y, width: rect.width, height: rect.height)
  }

  private func model(pictures: Int, mode: TogetherMode?) async throws -> MultiviewModel {
    guard let mode else {
      let rig = try MultiviewRig(live: MultiviewVideos.live(pictures), test: self)
      rigs.append(rig)
      rig.start()
      rig.show()
      await settle()
      return rig.model
    }
    let flights = Array([Flights.a, Flights.b, Flights.c, Flights.d].prefix(pictures))
    let rig = try await TogetherRig.make(showing: flights, test: self)
    rigs.append(rig)
    await rig.turnOn()
    rig.together.mode = mode
    return rig.model
  }

  func testTheHintIsDrawnInsideItsPlaceForTwoThreeAndFourPicturesPlainInLaunchAndInLand() async throws {
    let modes: [(String, TogetherMode?)] = [("plain", nil), ("launch", .launch), ("land", .land(.booster))]
    for (name, mode) in modes {
      for pictures in 2 ... 4 {
        let model = try await model(pictures: pictures, mode: mode)
        let label = "\(pictures) pictures, \(name)"
        XCTAssertEqual(model.tiles.count, pictures, label)
        XCTAssertTrue(model.showsHint, "\(label): the model does not show the hint")

        let drawn = try XCTUnwrap(ink(of: model), "\(label): nothing was drawn")
        let room = place(pictures: pictures, mode: mode).insetBy(dx: -1, dy: -1)
        XCTAssertTrue(room.contains(drawn), "\(label): drawn at \(drawn), outside its place \(room)")
        XCTAssertGreaterThan(drawn.width, 60, "\(label): too narrow to be the arrow and the word: \(drawn)")

        model.openControls(.first)
        XCTAssertNil(try ink(of: model), "\(label): the hint stayed with the controls open")
      }
    }
  }
}
