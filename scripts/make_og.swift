// 生成社交分享图 docs/og.png（1280×640）：GitHub 仓库预览、落地页 og:image 共用
import AppKit
let W: CGFloat = 1280, H: CGFloat = 640
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "docs/og.png"
let iconPath = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "docs/icon.png"
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W), pixelsHigh: Int(H), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext
let green = NSColor(srgbRed: 0.188, green: 0.82, blue: 0.345, alpha: 1)

ctx.setFillColor(NSColor(srgbRed: 0.027, green: 0.035, blue: 0.04, alpha: 1).cgColor)
ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
let glow = CGGradient(colorsSpace: nil, colors: [green.withAlphaComponent(0.22).cgColor, green.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 1010, y: 330), startRadius: 0, endCenter: CGPoint(x: 1010, y: 330), endRadius: 420, options: [])

if let icon = NSImage(contentsOfFile: iconPath) {
    icon.draw(in: CGRect(x: 840, y: 160, width: 330, height: 330))
}
func text(_ s: String, x: CGFloat, y: CGFloat, size: CGFloat, color: NSColor, weight: NSFont.Weight, mono: Bool = false) {
    let f = mono ? NSFont.monospacedSystemFont(ofSize: size, weight: weight) : NSFont.systemFont(ofSize: size, weight: weight)
    NSAttributedString(string: s, attributes: [.font: f, .foregroundColor: color, .kern: mono ? 0 : -size * 0.02])
        .draw(at: CGPoint(x: x, y: y))
}
text("ArgusLid", x: 90, y: 470, size: 34, color: green, weight: .semibold, mono: true)
text("Close the lid.", x: 90, y: 372, size: 64, color: .white, weight: .bold)
text("Screen goes dark.", x: 90, y: 298, size: 64, color: .white, weight: .bold)
text("Your Mac keeps working.", x: 90, y: 224, size: 64, color: green, weight: .bold)
text("合上盖子，屏幕熄灭，Mac 继续干活。", x: 90, y: 160, size: 30, color: NSColor.white.withAlphaComponent(0.7), weight: .medium)
text("Free & open source · macOS 14+ · gzhenghao.github.io/argus-lid", x: 90, y: 84, size: 20, color: NSColor.white.withAlphaComponent(0.45), weight: .regular, mono: true)
NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
