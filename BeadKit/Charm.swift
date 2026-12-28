import CoreGraphics

extension BeadArtwork {
    public static func charm(_ pattern: BeadPattern) throws -> CGImage {
        try draw(width: 1800, height: 1800) { context in
            CharmPainter(context: context).paint(pattern)
        }
    }
}

private struct CharmPainter {
    let context: CGContext

    private func shade(_ lightness: CGFloat, _ opacity: CGFloat) -> CGColor {
        CGColor(gray: lightness, alpha: opacity)
    }

    private func ramp(_ components: [CGFloat]) -> CGGradient {
        CGGradient(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                   colorComponents: components, locations: nil, count: components.count / 4)!
    }

    func paint(_ pattern: BeadPattern) {
        let c = context
        let backdrop = ramp([0.99, 0.98, 0.95, 1,   0.93, 0.93, 0.90, 1,   0.82, 0.86, 0.85, 1])
        c.drawLinearGradient(backdrop, start: .zero, end: CGPoint(x: 1550, y: 1800),
                             options: [.drawsAfterEndLocation])

        let side = pattern.board.side
        let occupied = pattern.cells.indices.filter { pattern.cells[$0] != nil }
        guard let first = occupied.first, let last = occupied.last else { return }
        let top = first / side, bottom = last / side
        let xs = occupied.map { $0 % side }
        let left = xs.min()!, right = xs.max()!
        let columns = CGFloat(right - left + 1), rows = CGFloat(bottom - top + 1)
        let pitch = min(1500 / columns, 1220 / rows)
        let origin = CGPoint(x: (1800 - pitch * columns) / 2, y: (1800 - pitch * rows + 310) / 2)
        func center(_ index: Int) -> CGPoint {
            CGPoint(x: origin.x + (CGFloat(index % side - left) + 0.5) * pitch,
                    y: origin.y + (CGFloat(index / side - top) + 0.5) * pitch)
        }
        let anchor = occupied.prefix(while: { $0 / side == top })
            .min { abs(center($0).x - 900) < abs(center($1).x - 900) } ?? first
        let pin = center(anchor)
        let ring = CGPoint(x: pin.x, y: origin.y - 195)
        c.setLineCap(.round)
        c.saveGState()
        c.setShadow(offset: CGSize(width: 12, height: -18), blur: 18, color: shade(0, 0.23))
        wire(CGPath(ellipseIn: disk(ring, radius: 119), transform: nil), width: 24)
        c.restoreGState()
        c.setStrokeColor(shade(0.18, 0.65))
        c.setLineWidth(2.6)
        c.strokeEllipse(in: disk(ring, radius: 119))
        let link = CGMutablePath()
        link.move(to: CGPoint(x: pin.x, y: ring.y + 119))
        link.addCurve(to: pin, control1: CGPoint(x: pin.x - 42, y: ring.y + 84),
                      control2: CGPoint(x: pin.x - 51, y: pin.y))
        wire(link, width: 11)

        let size = pitch * 1.035
        func tile(_ point: CGPoint) -> CGPath {
            let box = CGRect(x: point.x - size / 2, y: point.y - size / 2, width: size, height: size)
            return CGPath(roundedRect: box, cornerWidth: pitch * 0.30, cornerHeight: pitch * 0.30, transform: nil)
        }
        let silhouette = CGMutablePath()
        for index in occupied { silhouette.addPath(tile(center(index))) }

        c.saveGState()
        c.translateBy(x: pitch * 0.052, y: pitch * 0.16)
        c.setShadow(offset: CGSize(width: 21, height: -36), blur: 45, color: shade(0, 0.29))
        c.setFillColor(shade(0.14, 1))
        c.addPath(silhouette)
        c.fillPath()
        c.restoreGState()

        c.saveGState()
        c.translateBy(x: pitch * 0.052, y: pitch * 0.16)
        for index in occupied {
            c.addPath(tile(center(index)))
            c.setFillColor(pattern.cells[index]!.ink)
            c.fillPath()
        }
        c.addPath(silhouette)
        c.setFillColor(shade(0, 0.32))
        c.fillPath()
        c.restoreGState()

        let polish = ramp([1, 1, 1, 0.38,   1, 1, 1, 0.06,   1, 1, 1, 0,   0, 0, 0, 0.04,   0, 0, 0, 0.21])
        let recess = ramp([0, 0, 0, 0.38,   0, 0, 0, 0.2,   1, 1, 1, 0.38])
        for index in occupied {
            let p = center(index)
            let bead = tile(p)
            c.setFillColor(pattern.cells[index]!.ink)
            c.addPath(bead)
            c.fillPath()
            c.saveGState()
            c.addPath(bead)
            c.clip()
            let d = pitch * 0.44
            c.drawLinearGradient(polish, start: CGPoint(x: p.x - d, y: p.y - d),
                                 end: CGPoint(x: p.x + d, y: p.y + d),
                                 options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            c.restoreGState()

            c.addPath(bead)
            c.setStrokeColor(shade(0, 0.115))
            c.setLineWidth(0.022 * pitch)
            c.strokePath()
            c.setStrokeColor(shade(1, 0.34))
            c.setLineWidth(0.042 * pitch)
            c.move(to: CGPoint(x: p.x - 0.40 * pitch, y: p.y - 0.21 * pitch))
            c.addQuadCurve(to: CGPoint(x: p.x - 0.20 * pitch, y: p.y - 0.405 * pitch),
                           control: CGPoint(x: p.x - 0.38 * pitch, y: p.y - 0.39 * pitch))
            c.strokePath()
            let r = pitch * (0.145 + 0.005 * CGFloat(index * 17 % 5))
            c.saveGState()
            c.addEllipse(in: disk(p, radius: r))
            c.clip()
            c.drawLinearGradient(recess, start: CGPoint(x: p.x, y: p.y - r),
                                 end: CGPoint(x: p.x, y: p.y + r), options: [])
            c.restoreGState()
            c.setFillColor(shade(0.09, 0.72))
            c.fillEllipse(in: disk(p, radius: r * 0.57))
        }

        let front = CGMutablePath()
        front.move(to: CGPoint(x: pin.x, y: ring.y + 119))
        front.addCurve(to: pin, control1: CGPoint(x: pin.x + 40, y: ring.y + 94),
                       control2: CGPoint(x: pin.x + 41, y: pin.y + 6))
        c.saveGState()
        c.setShadow(offset: CGSize(width: 3, height: -5), blur: 6, color: shade(0, 0.30))
        wire(front, width: 12)
        c.restoreGState()
    }

    private func disk(_ p: CGPoint, radius: CGFloat) -> CGRect {
        CGRect(x: p.x - radius, y: p.y - radius, width: 2 * radius, height: 2 * radius)
    }

    private func wire(_ path: CGPath, width: CGFloat) {
        let c = context
        c.addPath(path)
        c.setLineWidth(width + 2)
        c.setStrokeColor(shade(0.24, 1))
        c.strokePath()
        c.saveGState()
        c.setShadow(offset: .zero, blur: 0, color: nil)
        c.addPath(path)
        c.setLineWidth(width)
        c.replacePathWithStrokedPath()
        c.clip()
        let metal = ramp([0.35, 0.32, 0.28, 1,  1, 1, 1, 1,  0.76, 0.74, 0.69, 1,
                          0.34, 0.33, 0.31, 1,  0.93, 0.92, 0.89, 1,  0.58, 0.57, 0.55, 1,
                          1, 1, 0.99, 1,  0.36, 0.36, 0.35, 1])
        let box = path.boundingBoxOfPath
        c.drawLinearGradient(metal, start: box.origin, end: CGPoint(x: box.maxX, y: box.maxY),
                             options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        c.translateBy(x: -width * 0.17, y: -width * 0.20)
        c.addPath(path)
        c.setLineWidth(width * 0.19)
        c.setStrokeColor(shade(1, 0.75))
        c.strokePath()
        c.restoreGState()
    }
}
