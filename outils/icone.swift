// Dessine l'icône d'iCleaner : swift outils/icone.swift <sortie.png>
import AppKit
let t = 1024.0
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let fond = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
NSGradient(starting: NSColor(srgbRed: 0.05, green: 0.45, blue: 0.50, alpha: 1), ending: NSColor(srgbRed: 0.20, green: 0.76, blue: 0.66, alpha: 1))!.draw(in: fond, angle: 90)
fond.addClip()
// Un balai incliné
let c = NSGraphicsContext.current!.cgContext
c.translateBy(x: t / 2 - 10, y: t / 2 + 20); c.rotate(by: -.pi / 5)
NSColor.white.setFill()
NSBezierPath(roundedRect: NSRect(x: -24, y: -10, width: 48, height: 350), xRadius: 24, yRadius: 24).fill()
NSBezierPath(roundedRect: NSRect(x: -112, y: -62, width: 224, height: 74), xRadius: 26, yRadius: 26).fill()
let brosse = NSBezierPath()
brosse.move(to: NSPoint(x: -104, y: -84)); brosse.line(to: NSPoint(x: 104, y: -84))
brosse.curve(to: NSPoint(x: 176, y: -300), controlPoint1: NSPoint(x: 118, y: -170), controlPoint2: NSPoint(x: 150, y: -240))
brosse.line(to: NSPoint(x: -176, y: -300))
brosse.curve(to: NSPoint(x: -104, y: -84), controlPoint1: NSPoint(x: -150, y: -240), controlPoint2: NSPoint(x: -118, y: -170))
NSColor(srgbRed: 1, green: 0.83, blue: 0.42, alpha: 1).setFill(); brosse.fill()
NSColor(srgbRed: 0.85, green: 0.62, blue: 0.20, alpha: 1).setStroke()
for x in [-60.0, 0, 60] {
    let p = NSBezierPath(); p.lineWidth = 12; p.lineCapStyle = .round
    p.move(to: NSPoint(x: x * 0.8, y: -150)); p.line(to: NSPoint(x: x * 1.4, y: -262)); p.stroke()
}
try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
