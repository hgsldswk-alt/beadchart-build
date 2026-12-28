import CoreGraphics

public enum BeadFraming: String, CaseIterable {
    case full, head
}

struct AnimalLandmarks {
    let eyes: [CGPoint]
    let nose: CGPoint?
    let ears: [CGPoint]

    static func rasterPoint(_ location: CGPoint, width: Int, height: Int) -> CGPoint? {
        guard (0...1).contains(location.x), (0...1).contains(location.y) else { return nil }
        return CGPoint(x: min(location.x * CGFloat(width), CGFloat(width) - 0.5),
                       y: min((1 - location.y) * CGFloat(height), CGFloat(height) - 0.5))
    }

    func headCrop(in subject: CGRect) -> CGRect? {
        guard let first = eyes.first else { return nil }
        let center: CGPoint
        let span: CGFloat
        if eyes.count == 2 {
            let other = eyes[1]
            center = CGPoint(x: (first.x + other.x) / 2, y: (first.y + other.y) / 2)
            span = hypot(first.x - other.x, first.y - other.y)
        } else if let nose {
            center = first
            span = 1.25 * hypot(first.x - nose.x, first.y - nose.y)
        } else {
            return nil
        }
        guard span >= 2, subject.contains(center) else { return nil }
        var left = center.x - 1.78 * span
        var right = center.x + 1.78 * span
        var top = center.y - 1.35 * span
        var bottom = center.y + 1.82 * span
        if let nose { bottom = max(bottom, nose.y + 1.18 * span) }
        for ear in ears {
            left = min(left, ear.x - 0.4 * span)
            right = max(right, ear.x + 0.4 * span)
            top = min(top, ear.y - 0.22 * span)
            bottom = max(bottom, ear.y + 0.4 * span)
        }
        if top - subject.minY < 0.6 * span { top = subject.minY }
        let frame = CGRect(x: left, y: top, width: right - left, height: bottom - top)
        return frame.integral.intersection(subject)
    }
}

extension BeadSource {
    static func upperCrop(in subject: CGRect, mask: [UInt8]?, stride: Int) -> CGRect {
        var center = subject.midX
        var width = subject.width * 0.76
        var height = subject.height * 0.62
        if let mask {
            let rows = max(1, Int(subject.height / 3))
            var left = Int(subject.maxX), right = -1, filled = 0
            for y in Int(subject.minY)..<(Int(subject.minY) + rows) {
                for x in Int(subject.minX)..<Int(subject.maxX) where mask[y * stride + x] >= 96 {
                    left = min(left, x)
                    right = max(right, x)
                    filled += 1
                }
            }
            if right >= left {
                center = CGFloat(left + right + 1) / 2
                width = min(subject.width, max(height, CGFloat(right - left + 1) * 1.12))
                if CGFloat(filled) < subject.width * CGFloat(rows) * 0.28 {
                    height = subject.height * 0.83
                }
            }
        }
        let x = max(subject.minX, min(center - width / 2, subject.maxX - width))
        return CGRect(x: x, y: subject.minY, width: width, height: height).integral.intersection(subject)
    }
}

struct PegLayout {
    let crop: CGRect
    let side: Int
    let pitch: Double
    let x0: Double
    let y0: Double

    init(crop: CGRect, side: Int) {
        let step = Double(max(crop.width, crop.height)) / Double(side - 2)
        func origin(mid: CGFloat, length: CGFloat) -> Double {
            let pegs = max(1, Int((Double(length) / step).rounded()))
            let center = Double((side - pegs) / 2) + Double(pegs) / 2
            return Double(mid) - center * step
        }
        self.crop = crop
        self.side = side
        pitch = step
        x0 = origin(mid: crop.midX, length: crop.width)
        y0 = origin(mid: crop.midY, length: crop.height)
    }

    func markings(_ points: AnimalLandmarks, in grid: [Lab?], on board: BeadBoard,
                  framing: BeadFraming, allowGlints: Bool, edge: Set<Int>) -> [Int: BeadColor] {
        let dark = board.outlineColor
        let glint = board == .mini && allowGlints ? board.colors.first { $0.code == "H2" } : nil
        var marks: [Int: BeadColor] = [:]

        func cell(_ x: Int, _ y: Int) -> Int? {
            guard x > 0, y > 0, x < side - 1, y < side - 1, grid[y * side + x] != nil else { return nil }
            return y * side + x
        }

        if let nose = points.nose, crop.contains(nose),
           let peg = cell(Int((Double(nose.x) - x0) / pitch), Int((Double(nose.y) - y0) / pitch)) {
            marks[peg] = dark
        }
        for eye in points.eyes where crop.contains(eye) {
            let x = (Double(eye.x) - x0) / pitch, y = (Double(eye.y) - y0) / pitch
            guard let pupil = cell(Int(x), Int(y)) else { continue }
            let size = framing == .head ? (board == .mini ? 3 : 2) : (board == .mini ? 2 : 1)
            var block = [pupil]
            for width in stride(from: size, through: 2, by: -1) {
                var distance = Double.infinity
                for top in (Int(y) - width + 1)...Int(y) {
                    for left in (Int(x) - width + 1)...Int(x) {
                        let dx = Double(left) + Double(width) / 2 - x
                        let dy = Double(top) + Double(width) / 2 - y
                        let d = dx * dx + dy * dy
                        guard d < distance else { continue }
                        let candidates = (0..<(width * width)).compactMap {
                            cell(left + $0 % width, top + $0 / width)
                        }
                        if candidates.count == width * width && candidates.allSatisfy({ marks[$0] == nil }) {
                            block = candidates
                            distance = d
                        }
                    }
                }
                if block.count > 1 { break }
            }
            for peg in block { marks[peg] = dark }
            if let glint, let peg = block.first(where: { $0 != pupil && !edge.contains($0) }) {
                marks[peg] = glint
            }
        }
        return marks
    }
}
