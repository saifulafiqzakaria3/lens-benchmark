import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import ImageIO
import Metal
import QuartzCore

/// Core Image on a Metal-backed context. Blur and colour matrix run in the
/// sRGB (gamma-encoded) working space, the space the other two stacks filter in.
final class LabFilter: @unchecked Sendable {
    // CIContext is thread-safe; CGImage is immutable.
    private let context: CIContext
    let source: CGImage

    private init(source: CGImage) {
        let device = MTLCreateSystemDefaultDevice()!
        let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
        context = CIContext(mtlDevice: device, options: [
            .workingColorSpace: sRGB,
            .outputColorSpace: sRGB,
            .cacheIntermediates: false,
        ])
        self.source = source
    }

    /// Decodes the bundled 4000 x 3000 JPEG once.
    static func load() async -> LabFilter? {
        await Task.detached(priority: .userInitiated) { () -> LabFilter? in
            guard let url = Bundle.main.url(forResource: "lab-12mp", withExtension: "jpg"),
                  let imageSource = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(imageSource, 0, [
                      kCGImageSourceShouldCacheImmediately: true,
                  ] as CFDictionary)
            else { return nil }
            return LabFilter(source: image)
        }.value
    }

    /// Gaussian blur (sigma 10 px), then sepia, on the full image. Returns the
    /// full-size output, rendered by the GPU into memory.
    func run() -> CGImage? {
        let input = CIImage(cgImage: source)
        let blur = CIFilter.gaussianBlur()
        blur.inputImage = input.clampedToExtent()
        blur.radius = 10 // CIGaussianBlur's radius is the standard deviation (sigma)
        let sepia = CIFilter.colorMatrix()
        sepia.inputImage = blur.outputImage?.cropped(to: input.extent)
        sepia.rVector = CIVector(x: 0.393, y: 0.769, z: 0.189, w: 0)
        sepia.gVector = CIVector(x: 0.349, y: 0.686, z: 0.168, w: 0)
        sepia.bVector = CIVector(x: 0.272, y: 0.534, z: 0.131, w: 0)
        sepia.aVector = CIVector(x: 0, y: 0, z: 0, w: 1)
        sepia.biasVector = CIVector(x: 0, y: 0, z: 0, w: 0)
        let clamp = CIFilter.colorClamp()
        clamp.inputImage = sepia.outputImage
        clamp.minComponents = CIVector(x: 0, y: 0, z: 0, w: 0)
        clamp.maxComponents = CIVector(x: 1, y: 1, z: 1, w: 1)
        guard let output = clamp.outputImage else { return nil }
        return context.createCGImage(output, from: input.extent)
    }
}

enum LabSort {
    /// xorshift32, seed 2463534242, 1,000,000 values.
    nonisolated static func generate() -> [UInt32] {
        var x: UInt32 = 2_463_534_242
        var values: [UInt32] = []
        values.reserveCapacity(1_000_000)
        for _ in 0..<1_000_000 {
            x ^= x << 13
            x ^= x >> 17
            x ^= x << 5
            values.append(x)
        }
        return values
    }

    nonisolated static func checksum(_ sorted: [UInt32]) -> String {
        "\(sorted[0]) / \(sorted[500_000]) / \(sorted[999_999])"
    }
}
