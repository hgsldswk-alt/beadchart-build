import XCTest
@testable import BeadKit

final class SilhouetteTests: XCTestCase {
    private let n = 13
    private let ink = Lab(red: 170, green: 84, blue: 56)

    private func body() -> [Lab?] {
        var grid = [Lab?](repeating: nil, count: n * n)
        for y in 1...4 {
            for x in 1...4 { grid[y * n + x] = ink }
        }
        return grid
    }

    func testTailLengthThresholdAndWidth() {
        for length in 1...5 {
            var grid = body()
            for x in 5..<(5 + length) { grid[3 * n + x] = ink }
            let result = Silhouette.reinforce(grid, side: n)
            let width = length < 3 ? 0 : 2
            XCTAssertEqual(result.compactMap { $0 }.count, 16 + length * width)
            for x in 5..<(5 + length) {
                let rows = (0..<n).filter { result[$0 * n + x] != nil }
                XCTAssertEqual(rows.count, width)
                if width == 2 {
                    XCTAssertTrue(rows.contains(3))
                    XCTAssertEqual(rows.last, rows.first.map { $0 + 1 })
                }
            }
        }
    }

    func testVerticalSpurGrowsInwardAndLeavesHoleAndRimEmpty() {
        var grid = body()
        grid[2 * n + 2] = nil
        for y in 5..<(n - 1) { grid[y * n + 1] = ink }
        let result = Silhouette.reinforce(grid, side: n)
        XCTAssertNil(result[2 * n + 2])
        for y in 5..<(n - 1) {
            XCTAssertNil(result[y * n])
            XCTAssertNotNil(result[y * n + 1])
            XCTAssertNotNil(result[y * n + 2])
            XCTAssertNil(result[y * n + 3])
        }
        XCTAssertTrue(result.suffix(n).allSatisfy { $0 == nil })
    }

    func testDiagonalAndSteppedBeaksHaveTwoPegConnectionsToBody() {
        let diagonal = (5...11).map { $0 * n + $0 }
        let steps = (5...11).map { x -> Int in
            let y = 3 + (x - 5) / 2
            return y * n + x
        }
        for branch in [diagonal, steps] {
            var grid = body()
            for p in branch { grid[p] = ink }
            let result = Silhouette.reinforce(grid, side: n)
            var stack = [n + 1]
            var visited = Set<Int>(), supported = Set<Int>()
            while let i = stack.popLast() {
                guard visited.insert(i).inserted else { continue }
                let block = [i, i + 1, i + n, i + n + 1]
                guard block.allSatisfy({ result.indices.contains($0) && result[$0] != nil }) else { continue }
                supported.formUnion(block)
                stack.append(contentsOf: [i - 1, i + 1, i - n, i + n])
            }
            XCTAssertTrue(branch.allSatisfy { supported.contains($0) })
            XCTAssertEqual(supported.count, result.compactMap { $0 }.count)
        }
    }

    func testShortBridgeBetweenSolidAreasIsNotATip() {
        var grid = body()
        for y in 1...4 {
            for x in 7...10 { grid[y * n + x] = ink }
        }
        for x in 5...6 { grid[3 * n + x] = ink }
        let result = Silhouette.reinforce(grid, side: n)
        for x in 5...6 {
            XCTAssertNotNil(result[3 * n + x])
            XCTAssertEqual((0..<n).compactMap { result[$0 * n + x] }.count, 2)
        }
    }

    func testUpdatedOutlineIncludesBothRowsOfTail() throws {
        var rgba = [UInt8](repeating: 0, count: 27 * 27 * 4)
        for y in 8...16 {
            for x in 3...(y == 12 ? 11 : 8) {
                let offset = (y * 27 + x) * 4
                for i in offset..<(offset + 4) { rgba[i] = 255 }
            }
        }
        let source = try BeadSource(width: 27, height: 27, rgba: rgba, mask: nil)
        let pattern = source.pattern(on: .midi)
        XCTAssertEqual(pattern.total, 6 * 9 + 3 * 2)
        for x in 10...12 {
            let colors = (0..<29).compactMap { pattern.cells[$0 * 29 + x] }
            XCTAssertEqual(colors, [BeadBoard.midi.outlineColor, BeadBoard.midi.outlineColor])
        }
    }
}
