// Composes the App Store screenshots: each raw simulator screenshot (raw/) on a canvas of the
// same pixel size in the app's harbor blue, with its headline on top in Atkinson Hyperlegible
// Next Bold. Writes final/ as sRGB PNGs without alpha, as App Store Connect wants.
//
// Run from this folder: swift compose.swift
// The font comes from KitchenUI, next to this repo (or pass its path as the first argument).
import AppKit
import CoreText
import ImageIO
import UniformTypeIdentifiers

let headlines = [
    "Seattle's best grocery sales, all in one place",
    "See what's cheap, and what to cook with it",
    "Find the one store that covers your list",
    "Search every store's flyer at once",
    "Alerts when your stores post new deals",
]
// The app's harbor blue (KitchenUI Palette accent "rain", light). White on it is 7.7:1.
let ground = CGColor(srgbRed: 0x24 / 255, green: 0x57 / 255, blue: 0x7A / 255, alpha: 1)
let ink = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)

let here = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let fontPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1]
    : here.appendingPathComponent("../../../../KitchenUI/Sources/KitchenUI/Resources/Fonts/AtkinsonHyperlegibleNext-Bold.ttf").standardized.path
guard let provider = CGDataProvider(url: URL(fileURLWithPath: fontPath) as CFURL), let cgFont = CGFont(provider) else {
    fatalError("Can't read the font at \(fontPath)")
}
let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

for device in ["iphone", "ipad"] {
    for (i, headline) in headlines.enumerated() {
        let name = "\(device)-\(i + 1).png"
        guard let src = CGImageSourceCreateWithURL(here.appendingPathComponent("raw/\(name)") as CFURL, nil),
              let shot = CGImageSourceCreateImageAtIndex(src, 0, nil) else { fatalError("Missing raw/\(name)") }
        let w = shot.width, h = shot.height
        let W = CGFloat(w), H = CGFloat(h)
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: srgb,
                            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.setFillColor(ground); ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))

        // Headline: about 7% of the width tall, centered, up to two lines.
        let font = CTFontCreateWithGraphicsFont(cgFont, W * 0.07, nil, nil)
        let para = NSMutableParagraphStyle(); para.alignment = .center; para.lineHeightMultiple = 1.05
        let text = NSAttributedString(string: headline, attributes: [
            .font: font, .foregroundColor: NSColor(cgColor: ink)!, .paragraphStyle: para])
        let framesetter = CTFramesetterCreateWithAttributedString(text)
        let textWidth = W * 0.86
        let size = CTFramesetterSuggestFrameSizeWithConstraints(framesetter, CFRange(), nil,
                                                                CGSize(width: textWidth, height: .greatestFiniteMagnitude), nil)
        let top = H * 0.045
        let textRect = CGRect(x: (W - textWidth) / 2, y: H - top - ceil(size.height), width: textWidth, height: ceil(size.height))
        let frame = CTFramesetterCreateFrame(framesetter, CFRange(), CGPath(rect: textRect, transform: nil), nil)
        let lines = (CTFrameGetLines(frame) as! [CTLine]).count
        precondition(lines <= 2, "\(name): headline runs to \(lines) lines")
        CTFrameDraw(frame, ctx)

        // Screenshot: about 82% of the width, centered under the headline, rounded corners;
        // smaller if it wouldn't otherwise fit above the bottom edge.
        let gap = H * 0.03, bottom = H * 0.03
        let room = textRect.minY - gap - bottom
        let scale = min(0.82, room / H)
        let sw = W * scale, sh = H * scale
        let rect = CGRect(x: (W - sw) / 2, y: textRect.minY - gap - sh, width: sw, height: sh)
        let radius = sw * 0.06
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -H * 0.004), blur: H * 0.012,
                      color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.3))
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.setFillColor(ground); ctx.fillPath()
        ctx.restoreGState()
        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.clip()
        ctx.interpolationQuality = .high
        ctx.draw(shot, in: rect)
        ctx.restoreGState()

        let out = here.appendingPathComponent("final/\(name)") as CFURL
        let dest = CGImageDestinationCreateWithURL(out, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
        precondition(CGImageDestinationFinalize(dest), "Couldn't write final/\(name)")
        print("final/\(name) \(w)x\(h), \(lines) line(s), screenshot at \(Int(scale * 100))%")
    }
}
