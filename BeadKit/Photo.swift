import CoreGraphics
import CoreImage
import Vision

public final class BeadEngine {
    private let context: CIContext
    private let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

    public init() {
        #if os(macOS) || targetEnvironment(simulator)
        context = CIContext(options: [.useSoftwareRenderer: true])
        #else
        context = CIContext()
        #endif
    }

    public func prepare(_ image: CIImage) throws -> BeadSource {
        let frame = try rasterize(image)
        let pixels = try Self.bytes(frame)
        var mask: [UInt8]?
        var unavailable = false
        do {
            mask = try foregroundAlpha(frame, cpuOnly: false)
        } catch {
            do {
                mask = try foregroundAlpha(frame, cpuOnly: true)
            } catch {
                unavailable = true
            }
        }
        let landmarks: AnimalLandmarks?
        do {
            landmarks = try animalLandmarks(frame, cpuOnly: false)
        } catch {
            landmarks = try? animalLandmarks(frame, cpuOnly: true)
        }
        return try BeadSource(width: frame.width, height: frame.height, rgba: pixels,
                              mask: mask, unavailable: unavailable, landmarks: landmarks)
    }

    private func animalLandmarks(_ frame: CGImage, cpuOnly: Bool) throws -> AnimalLandmarks? {
        let animals = VNRecognizeAnimalsRequest()
        let pose = VNDetectAnimalBodyPoseRequest()
        if cpuOnly {
            animals.usesCPUOnly = true
            pose.usesCPUOnly = true
        }
        try VNImageRequestHandler(cgImage: frame, options: [:]).perform([animals, pose])
        let pets = (animals.results ?? []).filter { animal in
            guard let label = animal.labels.first, label.confidence >= 0.35 else { return false }
            return label.identifier == VNAnimalIdentifier.cat.rawValue ||
                   label.identifier == VNAnimalIdentifier.dog.rawValue
        }.sorted { $0.boundingBox.width * $0.boundingBox.height > $1.boundingBox.width * $1.boundingBox.height }

        for pet in pets {
            for body in pose.results ?? [] {
                func point(_ name: VNAnimalBodyPoseObservation.JointName) -> CGPoint? {
                    guard let joint = try? body.recognizedPoint(name), joint.confidence >= 0.3,
                          pet.boundingBox.insetBy(dx: -0.02, dy: -0.02).contains(joint.location)
                    else { return nil }
                    return AnimalLandmarks.rasterPoint(joint.location, width: frame.width, height: frame.height)
                }
                let eyes = [point(.leftEye), point(.rightEye)].compactMap { $0 }
                let nose = point(.nose)
                guard !eyes.isEmpty || nose != nil else { continue }
                let ears = [point(.leftEarTop) ?? point(.leftEarMiddle),
                            point(.rightEarTop) ?? point(.rightEarMiddle)].compactMap { $0 }
                return AnimalLandmarks(eyes: eyes, nose: nose, ears: ears)
            }
        }
        return nil
    }

    private func rasterize(_ image: CIImage) throws -> CGImage {
        let rect = image.extent
        guard !rect.isEmpty, !rect.isInfinite, rect.width.isFinite, rect.height.isFinite,
              rect.minX.isFinite, rect.minY.isFinite else { throw BeadError.invalidRaster }
        let scale = min(1, 1600 / max(rect.width, rect.height))
        let normalized = image.transformed(by: CGAffineTransform(translationX: -rect.minX, y: -rect.minY))
        let reduced = normalized.transformed(by: CGAffineTransform(scaleX: scale, y: scale),
                                             highQualityDownsample: true)
        let area = CGRect(x: 0, y: 0, width: max(1, (rect.width * scale).rounded()),
                          height: max(1, (rect.height * scale).rounded()))
        guard let frame = context.createCGImage(reduced, from: area, format: .RGBA8,
                                                colorSpace: colorSpace) else { throw BeadError.renderingFailed }
        return frame
    }

    private func foregroundAlpha(_ frame: CGImage, cpuOnly: Bool) throws -> [UInt8]? {
        let request = VNGenerateForegroundInstanceMaskRequest()
        if cpuOnly { request.usesCPUOnly = true }
        let handler = VNImageRequestHandler(cgImage: frame, options: [:])
        try handler.perform([request])
        guard let result = request.results?.first, !result.allInstances.isEmpty else { return nil }
        let cutout = try result.generateMaskedImage(ofInstances: result.allInstances,
                                                   from: handler, croppedToInstancesExtent: false)
        let image = CIImage(cvPixelBuffer: cutout)
        guard image.extent.width == CGFloat(frame.width), image.extent.height == CGFloat(frame.height),
              let alphaImage = context.createCGImage(image, from: image.extent, format: .RGBA8,
                                                      colorSpace: colorSpace)
        else { throw BeadError.invalidRaster }
        let data = try Self.bytes(alphaImage)
        return stride(from: 3, to: data.count, by: 4).map { data[$0] }
    }

    static func bytes(_ image: CGImage) throws -> [UInt8] {
        let width = image.width, height = image.height
        let info = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        var rgba = [UInt8](repeating: 0, count: 4 * width * height)
        try rgba.withUnsafeMutableBytes { (buffer: UnsafeMutableRawBufferPointer) in
            guard let bitmap = CGContext(data: buffer.baseAddress, width: width, height: height,
                                         bitsPerComponent: 8, bytesPerRow: width * 4,
                                         space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info)
            else { throw BeadError.renderingFailed }
            bitmap.setBlendMode(.copy)
            bitmap.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return rgba
    }
}

public enum BeadArtwork {
    static func draw(width: Int, height: Int, _ paint: (CGContext) -> Void) throws -> CGImage {
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                  bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw BeadError.renderingFailed }
        ctx.translateBy(x: 0, y: CGFloat(height))
        ctx.scaleBy(x: 1, y: -1)
        paint(ctx)
        guard let output = ctx.makeImage() else { throw BeadError.renderingFailed }
        return output
    }
}
