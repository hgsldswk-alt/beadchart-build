import CoreGraphics

public enum BeadBoard: Int, CaseIterable {
    case midi = 29
    case mini = 52

    public var side: Int { rawValue }
    public var brand: String { self == .midi ? "Artkal S" : "MARD" }
    public var millimeters: Double { self == .midi ? 5 : 2.6 }
    public var colors: [BeadColor] { self == .midi ? Self.artkal : Self.mard }

    var outlineColor: BeadColor {
        let code = self == .midi ? "S13" : "H7"
        return colors.first(where: { $0.code == code })!
    }
}

public struct BeadColor: Hashable {
    public let code: String
    public let rgb: Int

    var ink: CGColor {
        CGColor(srgbRed: CGFloat((rgb >> 16) & 255) / 255,
                green: CGFloat((rgb >> 8) & 255) / 255,
                blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }

    var lab: Lab {
        Lab(red: Double(rgb >> 16), green: Double((rgb >> 8) & 255), blue: Double(rgb & 255))
    }
}
