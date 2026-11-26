// 丸秀のアプリアイコン（オリジナルデザイン）を 1024px PNG で書き出す
// 和紙色の角丸地 ＋ 朱色の筆の円（円相）＋ 明朝の「秀」＋ 罫線
import AppKit

let size: CGFloat = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon_1024.png"

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

// macOS アイコングリッド：824px の角丸四角
let body = NSRect(x: 100, y: 100, width: 824, height: 824)
let bodyPath = NSBezierPath(roundedRect: body, xRadius: 185, yRadius: 185)

// 影
NSGraphicsContext.saveGraphicsState()
let shadow = NSShadow()
shadow.shadowColor = NSColor(white: 0, alpha: 0.30)
shadow.shadowBlurRadius = 24
shadow.shadowOffset = NSSize(width: 0, height: -10)
shadow.set()
NSColor(calibratedRed: 0.97, green: 0.94, blue: 0.86, alpha: 1).setFill()
bodyPath.fill()
NSGraphicsContext.restoreGraphicsState()

// 和紙のグラデーション
NSGraphicsContext.saveGraphicsState()
bodyPath.addClip()
NSGradient(starting: NSColor(calibratedRed: 0.995, green: 0.98, blue: 0.94, alpha: 1),
           ending: NSColor(calibratedRed: 0.93, green: 0.88, blue: 0.77, alpha: 1))!
    .draw(in: body, angle: -90)

// メモ帳の罫線
NSColor(calibratedRed: 0.35, green: 0.55, blue: 0.75, alpha: 0.22).setStroke()
var y: CGFloat = 190
while y < 900 {
    let p = NSBezierPath()
    p.move(to: NSPoint(x: body.minX, y: y))
    p.line(to: NSPoint(x: body.maxX, y: y))
    p.lineWidth = 3
    p.stroke()
    y += 62
}
// 左の綴じ線（赤）
NSColor(calibratedRed: 0.80, green: 0.25, blue: 0.22, alpha: 0.35).setStroke()
let margin = NSBezierPath()
margin.move(to: NSPoint(x: 205, y: body.minY))
margin.line(to: NSPoint(x: 205, y: body.maxY))
margin.lineWidth = 4
margin.stroke()
NSGraphicsContext.restoreGraphicsState()

// 円相：太さを変えながら筆で描いたような朱色の円（少し開いた形）
let center = NSPoint(x: 518, y: 506)
let radius: CGFloat = 292
let startDeg: CGFloat = 112
let sweep: CGFloat = 322
let steps = 900
let vermilion = NSColor(calibratedRed: 0.12, green: 0.36, blue: 0.80, alpha: 1)  // 青
ctx.saveGState()
for i in 0...steps {
    let t = CGFloat(i) / CGFloat(steps)
    let ang = (startDeg - sweep * t) * .pi / 180
    // 入りは太く、終わりはかすれて細くなる
    let w = 30 + 46 * sin(.pi * min(t * 1.15, 1)) * (1 - 0.55 * t)
    let wobble = 6 * sin(t * 9)
    let r = radius + wobble
    let p = NSPoint(x: center.x + cos(ang) * r, y: center.y + sin(ang) * r)
    let alpha = t > 0.9 ? max(0.25, 1 - (t - 0.9) * 7) : 1
    vermilion.withAlphaComponent(alpha).setFill()
    NSBezierPath(ovalIn: NSRect(x: p.x - w / 2, y: p.y - w / 2, width: w, height: w)).fill()
}
ctx.restoreGState()

// 中央の「秀」
let glyph = "秀" as NSString
let font = NSFont(name: "HiraMinProN-W6", size: 360) ?? NSFont.boldSystemFont(ofSize: 360)
let attrs: [NSAttributedString.Key: Any] = [
    .font: font,
    .foregroundColor: NSColor(calibratedRed: 0.10, green: 0.09, blue: 0.08, alpha: 1),
]
let gs = glyph.size(withAttributes: attrs)
glyph.draw(at: NSPoint(x: center.x - gs.width / 2, y: center.y - gs.height / 2 + 6), withAttributes: attrs)

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("wrote \(out)")
