// Tiles screenshots into one README image: one row per screen, one column per stack.
// Usage: swift compose-shots.swift <out.png> <colTitle1,colTitle2,...> <rowTitle> <img1> <img2> ... [-- <rowTitle> <img...>]...
// Example:
//   swift scripts/tools/compose-shots.swift docs/images/lens-overview.png "SwiftUI,React Native,Flutter" \
//     Feed a.png b.png c.png -- Detail d.png e.png f.png
import AppKit

let args = Array(CommandLine.arguments.dropFirst())
guard args.count >= 4 else {
    FileHandle.standardError.write("usage: compose-shots.swift out.png cols rowTitle imgs... [-- rowTitle imgs...]\n".data(using: .utf8)!)
    exit(2)
}
let outPath = args[0]
let cols = args[1].split(separator: ",").map(String.init)
var rows: [(String, [String])] = []
var current: [String] = []
for a in args.dropFirst(2) {
    if a == "--" { rows.append((current[0], Array(current.dropFirst()))); current = [] } else { current.append(a) }
}
if !current.isEmpty { rows.append((current[0], Array(current.dropFirst()))) }

let shotW: CGFloat = 402, shotH: CGFloat = 874   // points; drawn at 1x for a small PNG
let gap: CGFloat = 40, margin: CGFloat = 48, header: CGFloat = 70, rowLabelW: CGFloat = 120
let width = margin * 2 + rowLabelW + CGFloat(cols.count) * shotW + CGFloat(cols.count - 1) * gap
let height = margin * 2 + header + CGFloat(rows.count) * shotH + CGFloat(rows.count - 1) * gap

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width), pixelsHigh: Int(height),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext
ctx.translateBy(x: 0, y: height); ctx.scaleBy(x: 1, y: -1)   // top-left origin

NSColor(calibratedRed: 0.965, green: 0.965, blue: 0.975, alpha: 1).setFill()
NSRect(x: 0, y: 0, width: width, height: height).fill()

func drawText(_ s: String, at p: CGPoint, size: CGFloat, weight: NSFont.Weight, color: NSColor, centerWidth: CGFloat? = nil) {
    let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color]
    let str = NSAttributedString(string: s, attributes: attrs)
    let sz = str.size()
    var x = p.x
    if let w = centerWidth { x += (w - sz.width) / 2 }
    ctx.saveGState()
    ctx.translateBy(x: x, y: p.y + sz.height); ctx.scaleBy(x: 1, y: -1)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
    str.draw(at: .zero)
    NSGraphicsContext.restoreGraphicsState()
    ctx.restoreGState()
}

let ink = NSColor(calibratedWhite: 0.1, alpha: 1), muted = NSColor(calibratedWhite: 0.45, alpha: 1)
for (i, c) in cols.enumerated() {
    let x = margin + rowLabelW + CGFloat(i) * (shotW + gap)
    drawText(c, at: CGPoint(x: x, y: margin), size: 34, weight: .semibold, color: ink, centerWidth: shotW)
}
for (r, row) in rows.enumerated() {
    let y = margin + header + CGFloat(r) * (shotH + gap)
    drawText(row.0, at: CGPoint(x: margin, y: y + shotH / 2 - 20), size: 28, weight: .medium, color: muted)
    for (i, path) in row.1.enumerated() where i < cols.count {
        guard let img = NSImage(contentsOfFile: path), let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            FileHandle.standardError.write("cannot read \(path)\n".data(using: .utf8)!); exit(1)
        }
        let x = margin + rowLabelW + CGFloat(i) * (shotW + gap)
        let rect = CGRect(x: x, y: y, width: shotW, height: shotH)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: 6), blur: 18, color: NSColor(calibratedWhite: 0, alpha: 0.18).cgColor)
        let path = CGPath(roundedRect: rect, cornerWidth: 44, cornerHeight: 44, transform: nil)
        ctx.addPath(path); ctx.setFillColor(NSColor.white.cgColor); ctx.fillPath()
        ctx.restoreGState()
        ctx.saveGState()
        ctx.addPath(path); ctx.clip()
        // CGContext draws images bottom-up; flip locally so the screenshot is upright.
        ctx.translateBy(x: rect.minX, y: rect.maxY); ctx.scaleBy(x: 1, y: -1)
        ctx.interpolationQuality = .high
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: shotW, height: shotH))
        ctx.restoreGState()
    }
}
NSGraphicsContext.restoreGraphicsState()
let data = rep.representation(using: .png, properties: [:])!
try! data.write(to: URL(fileURLWithPath: outPath))
print("wrote \(outPath) \(Int(width))x\(Int(height))")
