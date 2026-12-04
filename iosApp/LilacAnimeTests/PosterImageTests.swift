import XCTest
import UIKit
@testable import LilacAnime

final class PosterImageTests: XCTestCase {
    func testTargetBucketsSizes() {
        XCTAssertEqual(PosterImageStore.target(CGSize(width: 150, height: 205), scale: 3), 640)
        XCTAssertEqual(PosterImageStore.target(CGSize(width: 130, height: 195), scale: 3), 640)
        XCTAssertEqual(PosterImageStore.target(CGSize(width: 0, height: 0), scale: 2), 128)
        XCTAssertEqual(PosterImageStore.target(CGSize(width: 4000, height: 4000), scale: 3), 1920)
    }
    func testDecodeDownscalesAndCaches() async throws {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 900, height: 1200))
        let png = renderer.pngData { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 900, height: 1200))
        }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        try png.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let image = await PosterImageStore.shared.image(file.absoluteString, maxPixel: 256)
        XCTAssertEqual(image?.cgImage?.width, 192)
        XCTAssertEqual(image?.cgImage?.height, 256)
        XCTAssertTrue(PosterImageStore.shared.cached(file.absoluteString, maxPixel: 256) === image)
        XCTAssertNil(PosterImageStore.shared.cached(file.absoluteString, maxPixel: 512))
    }
    func testMissingAndNonMediaURLsDecodeToNil() async {
        let invalid = await PosterImageStore.shared.image("not a url", maxPixel: 256)
        let missing = await PosterImageStore.shared.image("file:///definitely/missing.png", maxPixel: 256)
        XCTAssertNil(invalid)
        XCTAssertNil(missing)
    }
}
