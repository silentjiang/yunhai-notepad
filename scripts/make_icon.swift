// 画 App 图标：蓝色封面的本子 + 横线纸 + 一朵云
import AppKit

let size = 1024
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
func fill(_ color: NSColor, _ path: NSBezierPath) { color.setFill(); path.fill() }
func round(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r)
}
let sky = NSColor(red: 0.13, green: 0.47, blue: 0.80, alpha: 1)
let back = round(100, 100, 824, 824, 185)
NSGradient(starting: NSColor(red: 0.42, green: 0.77, blue: 0.96, alpha: 1), ending: sky)!.draw(in: back, angle: -90)
fill(.white, round(262, 210, 500, 604, 44))
for i in 0..<4 { fill(NSColor(white: 0.80, alpha: 1), round(330, 290 + CGFloat(i) * 72, i == 0 ? 230 : 364, 20, 10)) }
for i in 0..<5 { fill(NSColor(red: 0.07, green: 0.28, blue: 0.52, alpha: 1), round(322 + CGFloat(i) * 88, 770, 28, 88, 14)) }
let cloud = NSBezierPath()
for (x, y, r) in [(440.0, 640.0, 46.0), (505.0, 668.0, 64.0), (580.0, 642.0, 50.0)] {
    cloud.appendOval(in: NSRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
}
fill(sky, cloud)
fill(sky, round(394, 594, 236, 60, 30))
NSGraphicsContext.current?.flushGraphics()
try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
