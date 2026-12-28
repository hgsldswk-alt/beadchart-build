import XCTest
@testable import BeadKit

final class PatternTests: XCTestCase {
    private func fixture(_ width: Int = 27, _ height: Int = 27, mask: [UInt8]? = nil,
                         transparent: (Int, Int) -> Bool = { _, _ in false }) throws -> BeadSource {
        var rgba: [UInt8] = []
        for y in 0..<height {
            for x in 0..<width {
                if transparent(x, y) {
                    rgba += [0, 0, 0, 0]
                } else {
                    rgba += [UInt8((x * 29) % 256), UInt8((y * 17) % 256), UInt8(((x + y) * 13) % 256), 255]
                }
            }
        }
        return try BeadSource(width: width, height: height, rgba: rgba, mask: mask)
    }

    func testBothBoardSizesAndBudgetsIncludeOutline() throws {
        let source = try fixture()
        for board in BeadBoard.allCases {
            let normal = source.pattern(on: board)
            XCTAssertEqual(board.side * board.side, normal.cells.count)
            XCTAssertGreaterThan(normal.counts.count, 1)
            XCTAssertLessThanOrEqual(normal.counts.count, 14)
            XCTAssertTrue(normal.counts.allSatisfy { board.colors.contains($0.color) })
            XCTAssertTrue(normal.counts.contains { $0.color == board.outlineColor })
            for limit in [1, 2, 6] {
                for outline in [true, false] {
                    let pattern = source.pattern(on: board, maxColors: limit, outline: outline)
                    XCTAssertLessThanOrEqual(pattern.counts.count, limit)
                    XCTAssertEqual(pattern.total, (board.side - 2) * (board.side - 2))
                }
            }
        }
    }

    func testCountsExactlyMatchOccupiedPegs() throws {
        let source = try fixture(27, 27) { x, y in (7...10).contains(x) && (4...15).contains(y) }
        let chart = source.pattern(on: .midi)
        XCTAssertEqual(chart.total, 27 * 27 - 4 * 12)
        XCTAssertEqual(chart.total, chart.counts.map { $0.count }.reduce(0, +))
        XCTAssertEqual(Set(chart.counts.map { $0.color }).count, chart.counts.count)
        for item in chart.counts {
            XCTAssertEqual(item.count, chart.cells.filter { $0 == item.color }.count)
        }
        XCTAssertEqual(chart.cells, source.pattern(on: .midi).cells)
    }

    func testNoObservationAndEmptyMaskFallBackToWholeImage() throws {
        let original = try fixture(40, 20)
        let empty = try fixture(40, 20, mask: [UInt8](repeating: 0, count: 800))
        XCTAssertEqual(original.foreground, .wholeImage)
        XCTAssertEqual(empty.foreground, .wholeImage)
        XCTAssertEqual(original.pattern(on: .mini).cells, empty.pattern(on: .mini).cells)
        XCTAssertEqual(empty.pattern(on: .mini).total, 50 * 25)
    }

    func testMaskCropsOffCenterSubjectAndKeepsOnePegMargin() throws {
        var mask = [UInt8](repeating: 0, count: 100 * 100)
        for y in 3..<13 {
            for x in 80..<100 { mask[y * 100 + x] = 255 }
        }
        let source = try fixture(100, 100, mask: mask)
        XCTAssertEqual(source.foreground, .vision)
        let result = source.pattern(on: .midi)
        XCTAssertNil(result.cells[13 * 29])
        XCTAssertNotNil(result.cells[13 * 29 + 1])
        XCTAssertNotNil(result.cells[13 * 29 + 27])
        XCTAssertNil(result.cells[13 * 29 + 28])
        XCTAssertNil(result.cells[5 * 29 + 14])
        XCTAssertNotNil(result.cells[14 * 29 + 14])
        XCTAssertNil(result.cells[23 * 29 + 14])
    }

    func testTransparentBackgroundAndHoleStayEmptyWithOutline() throws {
        let white = [UInt8](repeating: 255, count: 27 * 27 * 4)
        var rgba = white
        for i in 0..<(27 * 27) where i % 27 < 5 || i == 13 * 27 + 13 {
            rgba.replaceSubrange(4 * i..<(4 * i + 4), with: [0, 0, 0, 0])
        }
        let source = try BeadSource(width: 27, height: 27, rgba: rgba, mask: nil)
        let outlined = source.pattern(on: .midi)
        let plain = source.pattern(on: .midi, outline: false)
        XCTAssertEqual(outlined.total, 22 * 27 - 1)
        XCTAssertEqual(outlined.cells.map { $0 == nil }, plain.cells.map { $0 == nil })
        XCTAssertNil(outlined.cells[14 * 29 + 5])
        XCTAssertEqual(outlined.cells[14 * 29 + 6], BeadBoard.midi.outlineColor)
        XCTAssertNotEqual(plain.cells[14 * 29 + 6], BeadBoard.midi.outlineColor)
        XCTAssertNil(outlined.cells[14 * 29 + 14])
        XCTAssertNotEqual(outlined.cells[14 * 29 + 15], BeadBoard.midi.outlineColor)
    }

    func testCompletelyTransparentImageIsAnEmptyPattern() throws {
        let invisible = try fixture(10, 10, mask: [UInt8](repeating: 255, count: 100)) { _, _ in true }
        for board in BeadBoard.allCases {
            let result = invisible.pattern(on: board)
            XCTAssertTrue(result.cells.allSatisfy { $0 == nil })
            XCTAssertTrue(result.counts.isEmpty)
            XCTAssertEqual(result.total, 0)
        }
    }

    func testThinOpaqueSubjectsStillHaveOneRowOrColumn() throws {
        for (w, h) in [(1, 200), (200, 1)] {
            let source = try fixture(w, h)
            for board in BeadBoard.allCases {
                XCTAssertEqual(source.pattern(on: board).total, board.side - 2)
            }
        }
    }

    func testMalformedInputsAreRejected() {
        XCTAssertThrowsError(try BeadSource(width: 0, height: 1, rgba: [], mask: nil))
        XCTAssertThrowsError(try BeadSource(width: 1, height: 1, rgba: [0, 0, 0], mask: nil))
        XCTAssertThrowsError(try BeadSource(width: 1, height: 1, rgba: [0, 0, 0, 255], mask: []))
    }

    func testLabReferencesAndColorCatalogs() {
        let red = Lab(red: 255, green: 0, blue: 0)
        XCTAssertEqual(red.l, 62.796, accuracy: 0.002)
        XCTAssertEqual(red.a, 22.486, accuracy: 0.002)
        XCTAssertEqual(red.b, 12.585, accuracy: 0.002)
        XCTAssertEqual(BeadBoard.midi.colors.count, 156)
        XCTAssertEqual(BeadBoard.mini.colors.count, 221)
        for board in BeadBoard.allCases {
            let colors = board.colors
            XCTAssertEqual(Set(colors.map(\.code)).count, colors.count)
            XCTAssertEqual(Set(colors.map(\.rgb)).count, colors.count)
            for color in colors {
                XCTAssertEqual(Quantizer.map([color.lab], limit: 1, palette: colors), [color])
            }
        }
    }
}
