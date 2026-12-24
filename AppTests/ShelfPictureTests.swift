import ImageIO
import XCTest

final class ShelfPictureTests: XCTestCase {
  func testTheExtensionHoldsAPictureThatDecodesAtTheCardSize() throws {
    let plugIns = try XCTUnwrap(Bundle.main.builtInPlugInsURL, "the app has no plug-ins folder")
    let picture = plugIns.appending(path: "TopShelf.appex").appending(path: "ShelfPicture.png")
    XCTAssertTrue(FileManager.default.fileExists(atPath: picture.path), "the extension does not hold the picture")
    let source = try XCTUnwrap(CGImageSourceCreateWithURL(picture as CFURL, nil))
    let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
    XCTAssertEqual(image.width, 1816)
    XCTAssertEqual(image.height, 1024)
  }
}
