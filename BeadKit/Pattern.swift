import CoreGraphics

public struct BeadPattern {
    public let board: BeadBoard
    public let cells: [BeadColor?]
    public let landmarksUsed: Bool

    init(board: BeadBoard, cells: [BeadColor?], landmarksUsed: Bool = false) {
        self.board = board
        self.cells = cells
        self.landmarksUsed = landmarksUsed
    }

    public var total: Int { cells.reduce(0) { $0 + ($1 == nil ? 0 : 1) } }

    public var counts: [(color: BeadColor, count: Int)] {
        var quantities: [BeadColor: Int] = [:]
        for case let color? in cells { quantities[color, default: 0] += 1 }
        return quantities.map { (color: $0.key, count: $0.value) }
            .sorted { $0.count == $1.count ? $0.color.code < $1.color.code : $0.count > $1.count }
    }
}

public enum BeadError: Error {
    case invalidRaster, renderingFailed
}

public enum Foreground: String {
    case vision
    case wholeImage
    case visionUnavailable
}

public struct BeadSource {
    public let foreground: Foreground
    private let width: Int
    private let rgba: [UInt8]
    private let mask: [UInt8]?
    private let bounds: CGRect
    private let landmarks: AnimalLandmarks?
    private let head: CGRect
    private let croppedByPose: Bool

    init(width: Int, height: Int, rgba: [UInt8], mask: [UInt8]?, unavailable: Bool = false,
         landmarks: AnimalLandmarks? = nil) throws {
        guard (1...2048).contains(width), (1...2048).contains(height),
              rgba.count == width * height * 4, mask == nil || mask?.count == width * height
        else { throw BeadError.invalidRaster }

        self.width = width
        self.rgba = rgba
        var left = width, top = height, right = -1, bottom = -1
        if let mask {
            for i in mask.indices where mask[i] >= 96 && rgba[i * 4 + 3] > 0 {
                let x = i % width, y = i / width
                left = min(left, x)
                right = max(right, x)
                top = min(top, y)
                bottom = max(bottom, y)
            }
        }
        if right >= left && bottom >= top {
            foreground = .vision
            self.mask = mask
            bounds = CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1)
        } else {
            foreground = unavailable ? .visionUnavailable : .wholeImage
            self.mask = nil
            bounds = CGRect(x: 0, y: 0, width: width, height: height)
        }
        let subject = bounds
        let matte = self.mask
        func visible(_ point: CGPoint) -> Bool {
            guard subject.contains(point) else { return false }
            let index = Int(point.y) * width + Int(point.x)
            return (matte?[index] ?? 255) >= 96 && rgba[4 * index + 3] > 0
        }
        let features = landmarks.map {
            AnimalLandmarks(eyes: $0.eyes.filter(visible), nose: $0.nose.flatMap { visible($0) ? $0 : nil },
                            ears: $0.ears.filter { subject.contains($0) })
        }
        self.landmarks = features
        let crop = features?.headCrop(in: subject)
        croppedByPose = crop != nil
        head = crop ?? Self.upperCrop(in: subject, mask: matte, stride: width)
    }

    public func pattern(on board: BeadBoard, framing: BeadFraming = .full,
                        maxColors: Int = 14, outline: Bool = true) -> BeadPattern {
        let n = board.side
        let limit = max(1, min(maxColors, board.colors.count))
        let layout = PegLayout(crop: framing == .head ? head : bounds, side: n)
        let grid = Silhouette.reinforce(samples(layout), side: n)
        let edge = outline && limit > 1 ? Silhouette.outerEdge(grid, side: n) : []
        var cells = [BeadColor?](repeating: nil, count: n * n)
        let dark = board.outlineColor
        for index in edge { cells[index] = dark }

        var used = framing == .head && croppedByPose
        if limit > 1, let landmarks {
            let marks = layout.markings(landmarks, in: grid, on: board, framing: framing,
                                        allowGlints: limit >= 3, edge: edge)
            for (index, color) in marks { cells[index] = color }
            used = used || !marks.isEmpty
        }

        let reserved = Set(cells.compactMap { $0 }).count
        let indices = grid.indices.filter { grid[$0] != nil && cells[$0] == nil }
        let pixels = indices.compactMap { grid[$0] }
        let colors = Quantizer.map(pixels, limit: limit - reserved, palette: board.colors)
        for (index, color) in zip(indices, colors) { cells[index] = color }
        return BeadPattern(board: board, cells: cells, landmarksUsed: used)
    }

    private func samples(_ layout: PegLayout) -> [Lab?] {
        let side = layout.side
        var result = [Lab?](repeating: nil, count: side * side)
        for y in 1..<(side - 1) {
            for x in 1..<(side - 1) {
                let px = layout.x0 + Double(x) * layout.pitch
                let py = layout.y0 + Double(y) * layout.pitch
                result[y * side + x] = sample(px, py, layout.pitch, in: layout.crop)
            }
        }
        var sharpened = result
        for i in result.indices {
            guard var p = result[i] else { continue }
            let neighbors = [i - 1, i + 1, i - side, i + side].compactMap { result[$0]?.l }
            if !neighbors.isEmpty {
                let detail = p.l - neighbors.reduce(0, +) / Double(neighbors.count)
                let gain = max(-8, min(6, detail * 0.32))
                p.l = max(0, min(100, p.l + gain))
                sharpened[i] = p
            }
        }
        return sharpened
    }

    private func sample(_ x: Double, _ y: Double, _ pitch: Double, in crop: CGRect) -> Lab? {
        let left = max(Int(crop.minX), Int(x.rounded(.down)))
        let right = min(Int(crop.maxX), Int((x + pitch).rounded(.up)))
        let top = max(Int(crop.minY), Int(y.rounded(.down)))
        let bottom = min(Int(crop.maxY), Int((y + pitch).rounded(.up)))
        guard left < right, top < bottom else { return nil }
        var sample = DetailSample()
        for sy in top..<bottom {
            let dy = min(y + pitch, Double(sy + 1)) - max(y, Double(sy))
            for sx in left..<right {
                let i = sy * width + sx
                let dx = min(x + pitch, Double(sx + 1)) - max(x, Double(sx))
                let weight = dx * dy * Double(mask?[i] ?? 255) / 255
                sample.add(red: rgba[4 * i], green: rgba[4 * i + 1], blue: rgba[4 * i + 2],
                           alpha: rgba[4 * i + 3], weight: weight)
            }
        }
        let footprint = min(pitch, Double(crop.width)) * min(pitch, Double(crop.height))
        return sample.color(footprint: footprint)
    }
}
