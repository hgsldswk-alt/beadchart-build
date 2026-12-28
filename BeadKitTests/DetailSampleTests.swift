import XCTest
@testable import BeadKit

final class DetailSampleTests: XCTestCase {
    func testDarkPatchSurvivesButOneOutlierDoesNot() throws {
        func patch(_ count: Int) throws -> Lab {
            var sample = DetailSample()
            for i in 0..<100 {
                let v: UInt8 = i < count ? 10 : 210
                sample.add(red: v, green: v, blue: v, alpha: 255, weight: 1)
            }
            return try XCTUnwrap(sample.color(footprint: 100))
        }
        XCTAssertLessThan(try patch(7).l, 35)
        XCTAssertGreaterThan(try patch(1).l, 80)
    }

    func testMaskedOrTransparentBlackCannotTintThePeg() throws {
        var sample = DetailSample()
        for _ in 0..<50 {
            sample.add(red: 100, green: 80, blue: 50, alpha: 128, weight: 1)
            sample.add(red: 0, green: 0, blue: 0, alpha: 255, weight: 0)
            sample.add(red: 0, green: 0, blue: 0, alpha: 0, weight: 1)
        }
        XCTAssertNil(sample.color(footprint: 100))
        let actual = try XCTUnwrap(sample.color(footprint: 50))
        let expected = Lab(red: 199.21875, green: 159.375, blue: 99.609375)
        XCTAssertEqual(actual.squaredDistance(expected), 0, accuracy: 0.0001)
    }

    func testBlueReflectionSurvivesAgainstBlackFur() throws {
        var sample = DetailSample()
        for _ in 0..<92 { sample.add(red: 4, green: 4, blue: 7, alpha: 255, weight: 1) }
        for _ in 0..<8 { sample.add(red: 90, green: 120, blue: 166, alpha: 255, weight: 1) }
        let color = try XCTUnwrap(sample.color(footprint: 100))
        XCTAssertGreaterThan(color.l, 30)
        XCTAssertLessThan(color.b, -2)
    }

    func testSmallEyeWithoutPoseReachesTheChart() throws {
        let width = 270
        var rgba = [UInt8](repeating: 255, count: width * width * 4)
        for y in 134...135 {
            for x in 133...136 {
                let i = (y * width + x) * 4
                for channel in 0...2 { rgba[i + channel] = 0 }
            }
        }
        let source = try BeadSource(width: width, height: width, rgba: rgba, mask: nil)
        let pattern = source.pattern(on: .midi)
        let eye = try XCTUnwrap(pattern.cells[14 * 29 + 14])
        let coat = try XCTUnwrap(pattern.cells[14 * 29 + 15])
        XCTAssertFalse(pattern.landmarksUsed)
        XCTAssertLessThan(eye.lab.l, coat.lab.l - 40)
    }
}
