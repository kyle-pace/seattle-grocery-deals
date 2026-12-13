// Composes the App Store screenshots: each raw simulator screenshot (raw/) inside Apple's
// device frame (Silver iPhone 17 Pro Max, Silver iPad Pro 13" M5), on the app's harbor blue,
// with one headline on top in Atkinson Hyperlegible Next ExtraBold. Writes final/ as sRGB PNGs
// without alpha, at the sizes App Store Connect takes (1320x2868 and 2064x2752).
//
// The frames are Apple's Product Bezels (developer.apple.com/design/resources), used under
// Apple's Design Resources license. They are not in git: download Bezel-iPhone-17.dmg and
// Bezel-iPad-Pro-(M5).dmg, open them, and pass a folder that holds their PNGs anywhere beneath it.
//
// Run from this folder: swift compose.swift <bezels folder> [font path]
// The font comes from KitchenUI, next to this repo, unless a path is given.
import AppKit
import CoreText
import ImageIO
import UniformTypeIdentifiers

let headlines = [
    "Sales from Seattle's local and specialty grocers",
    "See what's cheap, and what to cook with it",
    "Find the one store that covers your list",
    "Search every store's flyer at once",
    "Alerts when your stores post new deals",
]
// The app's harbor blue (KitchenUI Palette accent "rain", light). White on it is 7.7:1.
let ground = CGColor(srgbRed: 0x24 / 255, green: 0x57 / 255, blue: 0x7A / 255, alpha: 1)
let ink = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)

struct Device {
    let prefix: String
    let bezelName: String
    let screenOrigin: CGPoint   // where the screen sits in the bezel PNG, from its bottom left
    let screenRadius: CGFloat   // rounds the screenshot's corners under the frame
}
let devices = [
    Device(prefix: "iphone", bezelName: "iPhone 17 Pro Max - Silver - Portrait.png",
           screenOrigin: CGPoint(x: 75, y: 66), screenRadius: 190),
    Device(prefix: "ipad", bezelName: "iPad Pro (M5) 13\" - Silver - Portrait.png",
           screenOrigin: CGPoint(x: 118, y: 124), screenRadius: 62),
]

let args = CommandLine.arguments
guard args.count > 1 else { fatalError("usage: swift compose.swift <bezels folder> [font path]") }
let here = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let bezelRoot = URL(fileURLWithPath: args[1])
let fontPath = args.count > 2 ? args[2]
    : here.appendingPathComponent("../../../../KitchenUI/Sources/KitchenUI/Resources/Fonts/AtkinsonHyperlegibleNext-ExtraBold.ttf").standardized.path
guard let provider = CGDataProvider(url: URL(fileURLWithPath: fontPath) as CFURL), let cgFont = CGFont(provider) else {
    fatalError("Can't read the font at \(fontPath)")
}
let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
let only = ProcessInfo.processInfo.environment["ONLY"]  // e.g. ONLY=iphone-1,ipad-1

func image(_ url: URL) -> CGImage {
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
          let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { fatalError("Can't read \(url.path)") }
    return img
}
func find(_ name: String) -> URL {
    let e = FileManager.default.enumerator(at: bezelRoot, includingPropertiesForKeys: nil)!
    for case let url as URL in e where url.lastPathComponent == name { return url }
    fatalError("No \(name) under \(bezelRoot.path)")
}

for device in devices {
    let bezel = image(find(device.bezelName))
    let BW = CGFloat(bezel.width), BH = CGFloat(bezel.height)
    for (i, headline) in headlines.enumerated() {
        let base = "\(device.prefix)-\(i + 1)"
        if let only, !only.split(separator: ",").contains(Substring(base)) { continue }
        let name = base + ".png"
        let shot = image(here.appendingPathComponent("raw/\(name)"))
        let w = shot.width, h = shot.height
        let W = CGFloat(w), H = CGFloat(h)

        // The screenshot inside the frame, at the frame's own size.
        let framed = CGContext(data: nil, width: bezel.width, height: bezel.height, bitsPerComponent: 8, bytesPerRow: 0,
                               space: srgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let screen = CGRect(origin: device.screenOrigin, size: CGSize(width: W, height: H))
        framed.interpolationQuality = .high
        framed.saveGState()
        framed.addPath(CGPath(roundedRect: screen, cornerWidth: device.screenRadius, cornerHeight: device.screenRadius, transform: nil))
        framed.clip()
        framed.draw(shot, in: screen)
        framed.restoreGState()
        framed.draw(bezel, in: CGRect(x: 0, y: 0, width: BW, height: BH))
        let phone = framed.makeImage()!

        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: srgb,
                            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.setFillColor(ground); ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))

        // Headline: about 7.4% of the width tall, centered, up to two lines; a longer one steps
        // down a little until it fits in two.
        let textWidth = W * 0.88
        let top = H * 0.05
        var scale: CGFloat = 0.074
        var frame: CTFrame, textRect: CGRect, lines: Int
        repeat {
            let font = CTFontCreateWithGraphicsFont(cgFont, W * scale, nil, nil)
            let para = NSMutableParagraphStyle(); para.alignment = .center; para.lineHeightMultiple = 1.02
            let text = NSAttributedString(string: headline, attributes: [
                .font: font, .foregroundColor: NSColor(cgColor: ink)!, .paragraphStyle: para])
            let framesetter = CTFramesetterCreateWithAttributedString(text)
            let size = CTFramesetterSuggestFrameSizeWithConstraints(framesetter, CFRange(), nil,
                                                                    CGSize(width: textWidth, height: .greatestFiniteMagnitude), nil)
            textRect = CGRect(x: (W - textWidth) / 2, y: H - top - ceil(size.height), width: textWidth, height: ceil(size.height))
            frame = CTFramesetterCreateFrame(framesetter, CFRange(), CGPath(rect: textRect, transform: nil), nil)
            lines = (CTFrameGetLines(frame) as! [CTLine]).count
            scale -= 0.001
        } while lines > 2 && scale > 0.06
        precondition(lines <= 2, "\(name): headline runs to \(lines) lines")
        CTFrameDraw(frame, ctx)

        // The framed device under the headline, as large as fits in 86% of the width; it may run
        // off the bottom edge a little so the screen gets the room.
        let gap = H * 0.035
        let dh = min(textRect.minY - gap + H * 0.06, W * 0.86 * BH / BW)
        let dw = dh * BW / BH
        let rect = CGRect(x: (W - dw) / 2, y: textRect.minY - gap - dh, width: dw, height: dh)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -H * 0.006), blur: H * 0.02,
                      color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.35))
        ctx.interpolationQuality = .high
        ctx.draw(phone, in: rect)
        ctx.restoreGState()

        let out = here.appendingPathComponent("final/\(name)") as CFURL
        let dest = CGImageDestinationCreateWithURL(out, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
        precondition(CGImageDestinationFinalize(dest), "Couldn't write final/\(name)")
        print("final/\(name) \(w)x\(h), \(lines) line(s) at \(String(format: "%.3f", scale + 0.001)), device \(Int(dw))x\(Int(dh)), bottom \(Int(rect.minY))")
    }
}
