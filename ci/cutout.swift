import Foundation
import CoreGraphics
import CoreImage

@main
struct ExportSamples {
    static func main() throws {
        let args = CommandLine.arguments
        guard args.count == 4 else { throw BeadError.invalidRaster }
        let url = URL(fileURLWithPath: args[1])
        let destination = URL(fileURLWithPath: args[2], isDirectory: true)
        let name = url.deletingPathExtension().lastPathComponent
        guard let photo = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]) else {
            throw BeadError.invalidRaster
        }
        let source = try BeadEngine().prepare(photo)
        let context = CIContext(options: [.useSoftwareRenderer: true])
        let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
        func export(_ board: BeadBoard, framing: BeadFraming) throws -> [String: Any] {
            try autoreleasepool {
                let pattern = source.pattern(on: board, framing: framing)
                let counts = pattern.counts
                let prefix = framing == .full ? "\(name)-\(board.side)" : "\(name)-head-\(board.side)"
                guard pattern.total > 0, pattern.cells.count == board.side * board.side,
                      counts.count <= 14, counts.map({ $0.count }).reduce(0, +) == pattern.total
                else { throw BeadError.invalidRaster }
                func save(_ image: CGImage, kind: String) throws -> String {
                    let filename = "\(prefix)-\(kind).png"
                    try context.writePNGRepresentation(of: CIImage(cgImage: image),
                                                       to: destination.appendingPathComponent(filename),
                                                       format: .RGBA8, colorSpace: srgb)
                    return filename
                }
                let chart = try save(BeadArtwork.chart(pattern), kind: "chart")
                let charm = try save(BeadArtwork.charm(pattern), kind: "charm")
                let quantities = Dictionary(uniqueKeysWithValues: counts.map { ($0.color.code, $0.count) })
                return [
                    "framing": framing.rawValue, "landmarksUsed": pattern.landmarksUsed,
                    "side": board.side, "brand": board.brand, "millimeters": board.millimeters,
                    "total": pattern.total, "counts": quantities, "chart": chart, "charm": charm
                ]
            }
        }
        var records: [[String: Any]] = []
        for framing in BeadFraming.allCases {
            for board in BeadBoard.allCases {
                records.append(try export(board, framing: framing))
            }
        }
        let report: [String: Any] = ["sample": name, "foreground": source.foreground.rawValue,
                                     "boards": records]
        let data = try JSONSerialization.data(withJSONObject: report, options: [.sortedKeys])
        try data.write(to: URL(fileURLWithPath: args[3]), options: .atomic)
    }
}
