import CoreGraphics

private func linear(_ channel: Double) -> Double {
    let v = channel / 255
    return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
}

extension BeadColor {
    var prefersBlackInk: Bool {
        let r = linear(Double(rgb >> 16))
        let g = linear(Double((rgb >> 8) & 255))
        let b = linear(Double(rgb & 255))
        return 0.2126 * r + 0.7152 * g + 0.0722 * b >= 0.179
    }
}

struct Lab {
    var l: Double
    var a: Double
    var b: Double

    init(_ l: Double, _ a: Double, _ b: Double) {
        self.l = l
        self.a = a
        self.b = b
    }

    init(red: Double, green: Double, blue: Double) {
        let r = linear(red), g = linear(green), b = linear(blue)
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        self.init(100 * (0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s),
                  100 * (1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s),
                  100 * (0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s))
    }

    func squaredDistance(_ other: Lab) -> Double {
        let dl = l - other.l, da = a - other.a, db = b - other.b
        let ab2 = da * da + db * db
        let dc = (a * a + b * b).squareRoot() - (other.a * other.a + other.b * other.b).squareRoot()
        let hue2 = max(0, ab2 - dc * dc)
        let yellow = max(0, min(b, other.b))
        let crossing = max(0, min(1, -8 * a * other.a))
        return dl * dl + 2 * ab2 + hue2 + 4 * crossing * yellow * yellow
    }

    static func + (lhs: Lab, rhs: Lab) -> Lab {
        Lab(lhs.l + rhs.l, lhs.a + rhs.a, lhs.b + rhs.b)
    }

    func divided(by n: Int) -> Lab {
        Lab(l / Double(n), a / Double(n), b / Double(n))
    }

    func nearest(_ candidates: [Lab]) -> Int {
        var best = 0
        var distance = Double.infinity
        for (i, color) in candidates.enumerated() {
            let d = squaredDistance(color)
            if d < distance {
                best = i
                distance = d
            }
        }
        return best
    }
}

enum Quantizer {
    static func map(_ pixels: [Lab], limit: Int, palette: [BeadColor]) -> [BeadColor] {
        guard !pixels.isEmpty else { return [] }
        let zero = Lab(0, 0, 0)
        let mean = pixels.reduce(zero, +).divided(by: pixels.count)
        var centers = [mean]
        var distance = [Double](repeating: .infinity, count: pixels.count)
        while centers.count < min(limit, pixels.count) {
            let seed = centers[centers.count - 1]
            var farthest = 0
            for i in pixels.indices {
                distance[i] = min(distance[i], pixels[i].squaredDistance(seed))
                if distance[i] > distance[farthest] { farthest = i }
            }
            if distance[farthest] < 9 { break }
            centers.append(pixels[farthest])
        }
        for _ in 0..<12 {
            var sums = [Lab](repeating: zero, count: centers.count)
            var counts = [Int](repeating: 0, count: centers.count)
            for pixel in pixels {
                let index = pixel.nearest(centers)
                sums[index] = sums[index] + pixel
                counts[index] += 1
            }
            var shift = 0.0
            for i in centers.indices where counts[i] > 0 {
                let next = sums[i].divided(by: counts[i])
                shift = max(shift, centers[i].squaredDistance(next))
                centers[i] = next
            }
            if shift < 0.01 { break }
        }

        let catalog = palette.map(\.lab)
        var selected: [Int] = []
        for center in centers {
            let index = center.nearest(catalog)
            if !selected.contains(index) { selected.append(index) }
        }
        let mapped = selected.map { catalog[$0] }
        return pixels.map { palette[selected[$0.nearest(mapped)]] }
    }
}
