import CoreGraphics
import XCTest
@testable import BeadKit

final class FramingTests: XCTestCase {
    private let pose = AnimalLandmarks(eyes: [CGPoint(x: 90, y: 65), CGPoint(x: 130, y: 65)],
                                       nose: CGPoint(x: 110, y: 87),
                                       ears: [CGPoint(x: 54, y: 8), CGPoint(x: 174, y: 13)])

    func testVisionCoordinatesAndEarToShoulderCrop() throws {
        let p = AnimalLandmarks.rasterPoint(CGPoint(x: 0.25, y: 0.75), width: 400, height: 200)
        XCTAssertEqual(p, CGPoint(x: 100, y: 50))
        XCTAssertNil(AnimalLandmarks.rasterPoint(CGPoint(x: -1, y: 1), width: 400, height: 200))
        let bounds = CGRect(x: 20, y: 4, width: 180, height: 260)
        let crop = try XCTUnwrap(pose.headCrop(in: bounds))
        XCTAssertTrue(bounds.contains(crop))
        for point in pose.ears + pose.eyes { XCTAssertTrue(crop.contains(point)) }
        XCTAssertEqual(crop.minY, bounds.minY)
        XCTAssertGreaterThan(crop.maxY, 120)
        XCTAssertLessThan(crop.maxY, 150)
        XCTAssertLessThan(crop.width, bounds.width)
    }

    func testUpperFallbackKeepsOffsetEarsAndMuzzle() {
        let subject = CGRect(x: 10, y: 6, width: 100, height: 120)
        let fallback = BeadSource.upperCrop(in: subject, mask: nil, stride: 120)
        XCTAssertEqual(fallback.minY, subject.minY)
        XCTAssertEqual(fallback.midX, subject.midX)
        XCTAssertLessThan(fallback.height, subject.height)
        var mask = [UInt8](repeating: 0, count: 120 * 150)
        for y in 6..<46 {
            for x in 80..<100 { mask[y * 120 + x] = 255 }
        }
        let crop = BeadSource.upperCrop(in: subject, mask: mask, stride: 120)
        XCTAssertTrue(subject.contains(crop))
        XCTAssertGreaterThan(crop.midX, subject.midX)
        XCTAssertTrue(crop.contains(CGPoint(x: 98, y: 98)))
        let single = AnimalLandmarks(eyes: [CGPoint(x: 80, y: 60)], nose: nil, ears: [])
        XCTAssertNil(single.headCrop(in: subject))
    }

    func testMarkingsShareGridCoordinatesAndColorBudget() throws {
        var rgba = [UInt8](repeating: 170, count: 220 * 260 * 4)
        for i in stride(from: 3, to: rgba.count, by: 4) { rgba[i] = 255 }
        let source = try BeadSource(width: 220, height: 260, rgba: rgba, mask: nil, landmarks: pose)
        let full = CGRect(x: 0, y: 0, width: 220, height: 260)
        let head = try XCTUnwrap(pose.headCrop(in: full))
        for board in BeadBoard.allCases {
            for framing in BeadFraming.allCases {
                let n = board.side
                let layout = PegLayout(crop: framing == .head ? head : full, side: n)
                let pattern = source.pattern(on: board, framing: framing, outline: false)
                XCTAssertTrue(pattern.landmarksUsed)
                XCTAssertLessThanOrEqual(pattern.counts.count, 14)
                let glints = pattern.cells.filter { $0?.code == "H2" }
                XCTAssertEqual(glints.count, board == .mini ? 2 : 0)
                let nose = try XCTUnwrap(pose.nose)
                for point in pose.eyes + [nose] {
                    let x = Int((Double(point.x) - layout.x0) / layout.pitch)
                    let y = Int((Double(point.y) - layout.y0) / layout.pitch)
                    XCTAssertEqual(pattern.cells[y * n + x], board.outlineColor)
                    if framing == .head && pose.eyes.contains(point) {
                        let dark = board.outlineColor
                        let blocks = [y * n + x, y * n + x - 1, (y - 1) * n + x, (y - 1) * n + x - 1]
                        XCTAssertTrue(blocks.contains { i in
                            [i, i + 1, i + n, i + n + 1].allSatisfy { pattern.cells[$0] == dark }
                        })
                    }
                }
                for limit in [1, 2, 3] {
                    let limited = source.pattern(on: board, framing: framing, maxColors: limit)
                    XCTAssertLessThanOrEqual(limited.counts.count, limit)
                    XCTAssertEqual(limited.total, pattern.total)
                }
            }
        }
    }

    func testPointsOutsideSubjectDoNotDrawOrChangeCrop() throws {
        let rgba = [UInt8](repeating: 255, count: 220 * 260 * 4)
        var mask = [UInt8](repeating: 0, count: 220 * 260)
        for y in 160..<250 {
            for x in 40..<180 { mask[y * 220 + x] = 255 }
        }
        let plain = try BeadSource(width: 220, height: 260, rgba: rgba, mask: mask)
        let missed = try BeadSource(width: 220, height: 260, rgba: rgba, mask: mask, landmarks: pose)
        for framing in BeadFraming.allCases {
            let pattern = missed.pattern(on: .midi, framing: framing)
            XCTAssertFalse(pattern.landmarksUsed)
            XCTAssertEqual(pattern.cells, plain.pattern(on: .midi, framing: framing).cells)
        }
    }

    func testHeadEyeShiftsToFitBesideTransparentHole() {
        let layout = PegLayout(crop: CGRect(x: 0, y: 0, width: 27, height: 27), side: 29)
        let points = AnimalLandmarks(eyes: [CGPoint(x: 9.1, y: 9.1)], nose: nil, ears: [])
        var grid = [Lab?](repeating: nil, count: 29 * 29)
        for y in 10...12 {
            for x in 10...12 { grid[y * 29 + x] = Lab(70, 0, 0) }
        }
        let marks = layout.markings(points, in: grid, on: .midi, framing: .head,
                                    allowGlints: true, edge: [])
        XCTAssertEqual(marks.count, 4)
        XCTAssertNotNil(marks[10 * 29 + 10])
        XCTAssertNotNil(marks[11 * 29 + 11])
        XCTAssertTrue(marks.keys.allSatisfy { grid[$0] != nil })
    }
}
