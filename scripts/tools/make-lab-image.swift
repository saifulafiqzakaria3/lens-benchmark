import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
// Deterministic 4000x3000 test image: colour gradients plus seeded noise, so JPEG size and decode cost look like a photo.
let w = 4000, h = 3000
var px = [UInt8](repeating: 0, count: w * h * 4)
var s: UInt32 = 2463534242
@inline(__always) func rnd() -> UInt32 { s ^= s << 13; s ^= s >> 17; s ^= s << 5; return s }
for y in 0..<h { for x in 0..<w {
  let i = (y * w + x) * 4
  let fx = Double(x) / Double(w), fy = Double(y) / Double(h)
  let n = Double(Int(rnd() % 61) - 30)
  let r = 40 + 170 * fx + 30 * sin(fy * 12) + n
  let g = 60 + 120 * fy + 40 * cos(fx * 9) + n
  let b = 150 - 90 * fx + 60 * sin((fx + fy) * 7) + n
  px[i] = UInt8(max(0, min(255, r))); px[i+1] = UInt8(max(0, min(255, g))); px[i+2] = UInt8(max(0, min(255, b))); px[i+3] = 255
}}
let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
let img = ctx.makeImage()!
let url = URL(fileURLWithPath: CommandLine.arguments[1])
let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, img, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
CGImageDestinationFinalize(dest)
