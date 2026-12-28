enum Silhouette {
    private static func boundary(_ grid: [Lab?], side: Int) -> (outside: Set<Int>, edge: Set<Int>) {
        var outside: Set<Int> = [0]
        var edge = Set<Int>()
        var stack = [0]
        while let i = stack.popLast() {
            for j in [i - side, i + side, i - 1, i + 1] {
                guard grid.indices.contains(j), abs(j % side - i % side) <= 1 else { continue }
                if grid[j] != nil {
                    edge.insert(j)
                } else if outside.insert(j).inserted {
                    stack.append(j)
                }
            }
        }
        return (outside, edge)
    }

    static func outerEdge(_ grid: [Lab?], side: Int) -> Set<Int> {
        boundary(grid, side: side).edge
    }

    private static func trim(_ grid: [Lab?], side: Int, body: Set<Int>, edge: Set<Int>) -> [Lab?] {
        let steps = [-side, -1, 1, side]
        let allSteps = steps + [-side - 1, -side + 1, side - 1, side + 1]
        var result = grid
        var seen = Set<Int>()
        for i in grid.indices where grid[i] != nil && !body.contains(i) && seen.insert(i).inserted {
            var stack = [i], branch = [Int]()
            var attached = false, hasTip = false
            while let p = stack.popLast() {
                branch.append(p)
                if edge.contains(p) && steps.filter({ grid[p + $0] != nil }).count < 2 { hasTip = true }
                for d in allSteps where grid[p + d] != nil {
                    if body.contains(p + d) { attached = true }
                    else if seen.insert(p + d).inserted { stack.append(p + d) }
                }
            }
            if attached && hasTip && branch.count < 3 {
                for p in branch { result[p] = nil }
            }
        }
        return result
    }

    static func reinforce(_ grid: [Lab?], side: Int) -> [Lab?] {
        func square(_ i: Int) -> [Int] { [i, i + 1, i + side, i + side + 1] }
        func inside(_ i: Int) -> Bool {
            let x = i % side, y = i / side
            return x > 0 && y > 0 && x < side - 2 && y < side - 2
        }
        let roots = grid.indices.filter { inside($0) && square($0).allSatisfy { grid[$0] != nil } }
        guard !roots.isEmpty else { return grid }
        let (outside, edge) = boundary(grid, side: side)
        let source = trim(grid, side: side, body: Set(roots.flatMap(square)), edge: edge)

        let steps = [-side, -1, 1, side]
        var parent = [Int](repeating: -1, count: grid.count)
        var claimed = Set<Int>()
        var targets: [(peg: Int, window: Int)] = []
        for root in roots where parent[root] == -1 {
            parent[root] = root
            var wave = [root]
            while !wave.isEmpty {
                var next = [Int]()
                while let i = wave.popLast() {
                    let pegs = square(i).filter { source[$0] != nil }
                    for p in pegs where claimed.insert(p).inserted { targets.append((p, i)) }
                    for d in steps {
                        let j = i + d
                        guard inside(j), parent[j] == -1 else { continue }
                        let block = square(j)
                        guard block.contains(where: { pegs.contains($0) }),
                              block.allSatisfy({ source[$0] != nil || outside.contains($0) }) else { continue }
                        parent[j] = i
                        if block.allSatisfy({ source[$0] != nil }) { wave.append(j) }
                        else { next.append(j) }
                    }
                }
                wave = next
            }
        }

        var result = source
        var covered = Set<Int>()
        for (peg, window) in targets.reversed() where !covered.contains(peg) {
            var i = window
            while parent[i] != -1 {
                let block = square(i)
                let color = block.compactMap { source[$0] }.first
                for p in block where result[p] == nil { result[p] = color }
                covered.formUnion(block)
                let previous = parent[i]
                parent[i] = -1
                i = previous
            }
        }
        return result
    }
}
