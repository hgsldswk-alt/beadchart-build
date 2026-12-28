import CoreGraphics

extension BeadArtwork {
    public static func chart(_ pattern: BeadPattern) throws -> CGImage {
        let page = ChartPage(pattern)
        return try draw(width: page.width, height: page.height) { page.paint($0) }
    }
}

private struct ChartPage {
    let pattern: BeadPattern
    let items: [(color: BeadColor, count: Int)]
    let pitch: Int
    let columns = 7
    let margin = 112
    let top = 216
    let rowHeight = 96
    var span: Int { pattern.board.side * pitch }
    var width: Int { span + 2 * margin }
    var height: Int { top + span + 224 + rowHeight * ((items.count + columns - 1) / columns) }

    let paper = CGColor(gray: 1, alpha: 1)
    let black = CGColor(gray: 0, alpha: 1)
    let navy = CGColor(srgbRed: 0.08, green: 0.17, blue: 0.22, alpha: 1)
    let secondary = CGColor(srgbRed: 0.29, green: 0.38, blue: 0.41, alpha: 1)
    let accent = CGColor(srgbRed: 0.02, green: 0.42, blue: 0.41, alpha: 1)

    init(_ pattern: BeadPattern) {
        self.pattern = pattern
        items = pattern.counts
        pitch = pattern.board == .midi ? 68 : 52
    }

    func paint(_ c: CGContext) {
        c.setFillColor(paper)
        c.fill(CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height)))
        c.translateBy(x: CGFloat(margin), y: CGFloat(top))
        let font = ChartLettering(c)
        let edge = CGFloat(span)
        let n = pattern.board.side

        font.write("\(n)×\(n)", 0, -121, 54, navy, weight: 1.45)
        c.setFillColor(accent)
        c.fill(CGRect(x: 275, y: -152, width: 5, height: 62))
        font.write(pattern.board.brand.uppercased(), 316, -121, 35, navy, weight: 1.45)
        font.write(pattern.board == .midi ? "5 MM" : "2.6 MM", 606, -121, 29, secondary)
        font.write("\(items.count) COLORS", edge - 326, -121, 28, secondary, align: .right)
        font.write("\(pattern.total) BEADS", edge, -121, 32, navy, align: .right, weight: 1.45)

        let step = CGFloat(pitch)
        for (i, cell) in pattern.cells.enumerated() {
            guard let color = cell else { continue }
            let x = CGFloat(i % n) * step
            let y = CGFloat(i / n) * step
            c.setFillColor(color.ink)
            c.fill(CGRect(x: x, y: y, width: step, height: step))
            let ink = color.prefersBlackInk ? black : paper
            font.write(color.code, x + step / 2, y + step / 2, 17, ink, align: .center)
        }

        for i in 1..<n {
            let major = i.isMultiple(of: 5)
            let pos = CGFloat(i) * step
            let lines = [CGPoint(x: pos, y: 0), CGPoint(x: pos, y: edge),
                         CGPoint(x: 0, y: pos), CGPoint(x: edge, y: pos)]
            c.setStrokeColor(CGColor(gray: 1, alpha: major ? 0.65 : 0.34))
            c.setLineWidth(major ? 6 : 2)
            c.strokeLineSegments(between: lines)
            c.setStrokeColor(CGColor(gray: 0, alpha: major ? 0.54 : 0.24))
            c.setLineWidth(major ? 3 : 1)
            c.strokeLineSegments(between: lines)
        }
        c.setStrokeColor(navy)
        c.stroke(CGRect(x: 0, y: 0, width: edge, height: edge), width: 4)
        for i in 1...n {
            let pos = (CGFloat(i) - 0.5) * step
            let major = i.isMultiple(of: 5)
            let ink = major ? accent : secondary
            let size: CGFloat = major ? 21 : 17
            for axis in [CGFloat(-38), edge + 38] {
                font.write(String(i), pos, axis, size, ink, align: .center)
                font.write(String(i), axis, pos, size, ink, align: .center)
            }
        }

        guard !items.isEmpty else { return }
        font.write("COLOR KEY", 0, edge + 118, 24, accent, weight: 1.45)
        c.setFillColor(CGColor(gray: 0.8, alpha: 1))
        c.fill(CGRect(x: 210, y: edge + 117, width: edge - 210, height: 2))
        let gap: CGFloat = 44
        let stride = (edge + gap) / CGFloat(columns)
        for (i, item) in items.enumerated() {
            let left = CGFloat(i % columns) * stride
            let mid = edge + 192 + CGFloat((i / columns) * rowHeight)
            let swatch = CGRect(x: left, y: mid - 27, width: 54, height: 54)
            c.setFillColor(item.color.ink)
            c.fillEllipse(in: swatch)
            c.setFillColor(paper)
            c.fillEllipse(in: swatch.insetBy(dx: 20, dy: 20))
            c.setStrokeColor(CGColor(gray: 0, alpha: 0.28))
            c.setLineWidth(2)
            c.strokeEllipse(in: swatch)
            c.strokeEllipse(in: swatch.insetBy(dx: 20, dy: 20))
            font.write(item.color.code, left + 70, mid, 22, navy, weight: 1.45)
            font.write("×\(item.count)", left + stride - gap, mid, 22, secondary, align: .right)
        }
    }
}

private final class ChartLettering {
    enum Alignment { case left, center, right }
    private let context: CGContext
    private var paths: [Character: CGPath] = [:]

    init(_ c: CGContext) { context = c }

    func write(_ string: String, _ x: CGFloat, _ y: CGFloat, _ height: CGFloat, _ ink: CGColor,
               align: Alignment = .left, weight: CGFloat = 1.25) {
        let c = context
        let advance: CGFloat = 8.5
        let width = CGFloat(string.count - 1) * advance + 6
        let origin: CGFloat
        switch align {
        case .left: origin = 0
        case .center: origin = -width / 2
        case .right: origin = -width
        }
        c.saveGState()
        c.translateBy(x: x, y: y)
        c.scaleBy(x: height / 10, y: height / 10)
        c.translateBy(x: origin, y: -5)
        c.setStrokeColor(ink)
        c.setLineWidth(weight)
        c.setLineCap(.round)
        c.setLineJoin(.round)
        for ch in string {
            if ch != " " {
                if let path = paths[ch] {
                    c.addPath(path)
                } else {
                    let path = Self.glyph(ch)
                    paths[ch] = path
                    c.addPath(path)
                }
                c.strokePath()
            }
            c.translateBy(x: advance, y: 0)
        }
        c.restoreGState()
    }

    private static func glyph(_ ch: Character) -> CGPath {
        let p = CGMutablePath()
        func m(_ x: CGFloat, _ y: CGFloat) { p.move(to: CGPoint(x: x, y: y)) }
        func l(_ x: CGFloat, _ y: CGFloat) { p.addLine(to: CGPoint(x: x, y: y)) }
        func b(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat, _ x: CGFloat, _ y: CGFloat) {
            p.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: a, y: b), control2: CGPoint(x: c, y: d))
        }
        switch ch {
        case "0", "O":
            p.addRoundedRect(in: CGRect(x: 0, y: 0, width: 6, height: 10), cornerWidth: 3, cornerHeight: 3)
        case "1":
            m(0.5, 2); l(3.3, 0); l(3.3, 10); m(0.7, 10); l(5.9, 10)
        case "2":
            m(0, 2.4); b(0.6, -1.1, 6, -0.9, 6, 2.6); b(6, 4.4, 4.9, 4.9, 0, 10); l(6, 10)
        case "3":
            m(0, 0); l(5.8, 0); l(2.1, 4.3); b(8.4, 3.4, 6.4, 12.8, 0, 9)
        case "4":
            m(4.6, 10); l(4.6, 0); l(0, 6.8); l(6, 6.8)
        case "5":
            m(5.7, 0); l(0.6, 0); l(0.3, 4.6); b(7.5, 1.3, 7.9, 12.9, 0, 9)
        case "6":
            m(5.2, 0.4); b(1.6, -1, 0, 1.5, 0, 6.8)
            p.addEllipse(in: CGRect(x: 0, y: 4, width: 6, height: 6))
        case "7":
            m(0, 0); l(6, 0); l(1.6, 10)
        case "8":
            p.addEllipse(in: CGRect(x: 0.4, y: 0, width: 5.2, height: 4.7))
            p.addEllipse(in: CGRect(x: 0, y: 4.7, width: 6, height: 5.3))
        case "9":
            p.addEllipse(in: CGRect(x: 0, y: 0, width: 6, height: 6))
            m(6, 3.2); b(6, 8.5, 4.4, 11, 0.8, 9.6)
        case "A":
            m(0, 10); l(3, 0); l(6, 10); m(1, 6.7); l(5, 6.7)
        case "B":
            m(0, 10); l(0, 0); l(3.1, 0); b(6.6, 0, 6.6, 4.7, 3.1, 4.7); l(0, 4.7)
            m(3.1, 4.7); b(7, 4.7, 7, 10, 3.1, 10); l(0, 10)
        case "C", "G":
            m(5.8, 1.3); b(4.4, -1, 0, -0.5, 0, 3.4); l(0, 6.6); b(0, 10.5, 4.4, 11, 5.8, 8.7)
            if ch == "G" { l(5.8, 5.5); l(3.1, 5.5) }
        case "D":
            m(0, 10); l(0, 0); l(2.3, 0); b(7.3, 0, 7.3, 10, 2.3, 10); l(0, 10)
        case "E", "F":
            m(6, 0); l(0, 0); l(0, 10)
            if ch == "E" { l(6, 10) }
            m(0, 4.8); l(4.9, 4.8)
        case "H":
            m(0, 0); l(0, 10); m(0, 5); l(6, 5); m(6, 0); l(6, 10)
        case "K":
            m(0, 0); l(0, 10); m(0, 6); l(5.7, 0); m(2.2, 3.8); l(6, 10)
        case "L":
            m(0, 0); l(0, 10); l(6, 10)
        case "M":
            m(0, 10); l(0, 0); l(3, 5.8); l(6, 0); l(6, 10)
        case "R":
            m(0, 10); l(0, 0); l(3, 0); b(7, 0, 7, 5.4, 3, 5.4); l(0, 5.4); m(3, 5.4); l(6, 10)
        case "S":
            m(5.7, 1); b(4.5, -0.7, 0.1, -0.4, 0.1, 2.4)
            b(0.1, 5.9, 6, 4.1, 6, 7.5); b(6, 10.3, 1.8, 10.9, 0, 8.8)
        case "T":
            m(0, 0); l(6, 0); m(3, 0); l(3, 10)
        case "Y":
            m(0, 0); l(3, 5.2); l(6, 0); m(3, 5.2); l(3, 10)
        case "×":
            m(0.3, 2.3); l(5.7, 7.7); m(0.3, 7.7); l(5.7, 2.3)
        case ".":
            m(3, 9.4); l(3, 10)
        default:
            assertionFailure("Unmapped chart character: \(ch)")
        }
        return p
    }
}
