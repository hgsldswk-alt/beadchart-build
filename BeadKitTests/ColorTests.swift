import XCTest
@testable import BeadKit

final class ColorTests: XCTestCase {
    func testOKLabReferencesAndHueWeight() {
        let blue = Lab(red: 0, green: 0, blue: 255)
        XCTAssertEqual(blue.l, 45.201, accuracy: 0.002)
        XCTAssertEqual(blue.a, -3.246, accuracy: 0.002)
        XCTAssertEqual(blue.b, -31.153, accuracy: 0.002)

        let base = Lab(60, 8, 0)
        let shifted = Lab(60, 8, 3)
        XCTAssertEqual(base.squaredDistance(base), 0)
        XCTAssertEqual(base.squaredDistance(shifted), shifted.squaredDistance(base))
        XCTAssertGreaterThan(base.squaredDistance(shifted), base.squaredDistance(Lab(60, 11, 0)))
        XCTAssertEqual(Lab(60, 0, 0).squaredDistance(Lab(65, 0, 0)), 25)
    }

    func testGoldenFurKeepsWarmMidtonesAndBrownShadows() throws {
        let samples = [Lab(red: 215, green: 178, blue: 125), Lab(red: 166, green: 133, blue: 72),
                       Lab(red: 177, green: 151, blue: 97), Lab(red: 131, green: 107, blue: 49)]
        for board in BeadBoard.allCases {
            let beads = Quantizer.map(samples, limit: 4, palette: board.colors)
            XCTAssertEqual(beads.count, samples.count)
            for bead in beads {
                XCTAssertGreaterThan(bead.lab.a, 0, bead.code)
                XCTAssertGreaterThan(bead.lab.b, 0, bead.code)
            }
            let highlight = try XCTUnwrap(beads.first)
            let shadow = try XCTUnwrap(beads.last)
            XCTAssertGreaterThan(highlight.lab.l - shadow.lab.l, 15)
        }
    }

    func testLetteringContrastUsesLinearLuminance() {
        XCTAssertFalse(BeadColor(code: "X", rgb: 0x757575).prefersBlackInk)
        XCTAssertTrue(BeadColor(code: "Y", rgb: 0x767676).prefersBlackInk)
    }
}
