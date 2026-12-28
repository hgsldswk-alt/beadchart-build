private struct ColorMass {
    var area = 0.0
    var r = 0.0, g = 0.0, b = 0.0

    mutating func add(_ other: ColorMass, fraction: Double = 1) {
        area += other.area * fraction
        r += other.r * fraction
        g += other.g * fraction
        b += other.b * fraction
    }

    var brightness: Double { (0.21 * r + 0.72 * g + 0.07 * b) / area }
    var color: Lab { Lab(red: r / area, green: g / area, blue: b / area) }
}

struct DetailSample {
    private var total = ColorMass()
    private var bins = [ColorMass](repeating: ColorMass(), count: 16)

    mutating func add(red: UInt8, green: UInt8, blue: UInt8, alpha: UInt8, weight: Double) {
        guard alpha > 0, weight > 0 else { return }
        let pixel = ColorMass(area: weight * Double(alpha) / 255,
                              r: weight * Double(red), g: weight * Double(green), b: weight * Double(blue))
        total.add(pixel)
        bins[min(15, Int(pixel.brightness / 16))].add(pixel)
    }

    func color(footprint: Double) -> Lab? {
        guard total.area > 0, total.area >= 0.36 * footprint else { return nil }
        guard total.area >= 4 else { return total.color }
        let mean = total.brightness
        let dark = tail(bright: false)
        let light = tail(bright: true)
        let contrast = mean - dark.brightness
        let lift = light.brightness - mean
        if mean < 60 && lift > max(55, 2 * contrast) && light.b >= light.r * 0.95 {
            return mix(light, amount: 0.58)
        }
        if contrast >= 64 || (dark.brightness < 26 && contrast >= 38) {
            let strength = min(0.88, 0.45 + contrast / 220)
            return mix(dark, amount: strength * contrast / max(contrast, lift))
        }
        return total.color
    }

    private func tail(bright: Bool) -> ColorMass {
        let target = max(2, 0.06 * total.area)
        var selected = ColorMass()
        for i in bins.indices {
            let bin = bins[bright ? bins.count - 1 - i : i]
            guard bin.area > 0 else { continue }
            selected.add(bin, fraction: min(1, (target - selected.area) / bin.area))
            if selected.area >= target { break }
        }
        return selected
    }

    private func mix(_ detail: ColorMass, amount: Double) -> Lab {
        var result = ColorMass()
        result.add(total, fraction: (1 - amount) / total.area)
        result.add(detail, fraction: amount / detail.area)
        return result.color
    }
}
