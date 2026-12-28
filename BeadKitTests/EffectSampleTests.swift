import CoreGraphics
import CoreImage
import XCTest
@testable import BeadKit

final class EffectSampleTests: XCTestCase {
    func testAllFiveBundledPhotosDecode() throws {
        let bundle = Bundle(for: EffectSampleTests.self)
        let context = CIContext(options: [.useSoftwareRenderer: true])
        let samples = [("cat", 2392, 2500), ("dog", 1920, 1285), ("rabbit", 960, 1194),
                       ("bird", 960, 720), ("toy", 960, 640)]
        for (name, width, height) in samples {
            try autoreleasepool {
                let url = try XCTUnwrap(bundle.url(forResource: name, withExtension: "jpg", subdirectory: "input"))
                let photo = try XCTUnwrap(CIImage(contentsOf: url, options: [.applyOrientationProperty: true]))
                XCTAssertEqual(photo.extent.width, CGFloat(width), name)
                XCTAssertEqual(photo.extent.height, CGFloat(height), name)
                let small = photo.transformed(by: CGAffineTransform(scaleX: 0.1, y: 0.1))
                XCTAssertNotNil(context.createCGImage(small, from: small.extent.integral), name)
            }
        }
    }

    func testTopLeftCoordinatesAndAlpha() throws {
        let image = try BeadArtwork.draw(width: 2, height: 2) { c in
            c.clear(CGRect(x: 0, y: 0, width: 2, height: 2))
            c.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
            c.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        let pixels = try BeadEngine.bytes(image)
        XCTAssertEqual(Array(pixels.prefix(4)), [255, 0, 0, 255])
        XCTAssertTrue(pixels.dropFirst(4).allSatisfy { $0 == 0 })
    }

    func testPairedArtworkUsesChartAndCharmDimensions() throws {
        for board in BeadBoard.allCases {
            try autoreleasepool {
                let side = board.side
                var cells = [BeadColor?](repeating: nil, count: side * side)
                for y in 1..<(side - 1) {
                    for x in 1..<(side - 1) {
                        cells[y * side + x] = board.colors[(x + y) % 14]
                    }
                }
                let pattern = BeadPattern(board: board, cells: cells)
                let chart = try BeadArtwork.chart(pattern)
                XCTAssertEqual(chart.width, side == 29 ? 2196 : 2928)
                XCTAssertEqual(chart.height, side == 29 ? 2604 : 3336)
                let charm = try BeadArtwork.charm(pattern)
                XCTAssertEqual(charm.width, 1800)
                XCTAssertEqual(charm.height, 1800)
            }
        }
    }
}
