import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// Original vector artwork. Render each iconset resolution directly for crisp
// small sizes. No external images, font dependencies or network requests.
guard CommandLine.arguments.count == 2 else { fatalError("Usage: render-icon.swift <AppIcon.iconset>") }
let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
let space = CGColorSpaceCreateDeviceRGB()
func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: r, green: g, blue: b, alpha: a)
}
let sizes: [(String, Int)] = [
    ("icon_16x16", 16), ("icon_16x16@2x", 32),
    ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256),
    ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024)
]
for (name, pixels) in sizes {
    guard let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
        bytesPerRow: pixels * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { fatalError("CGContext") }
    ctx.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 198, cornerHeight: 198, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 30, color: color(0.03,0.07,0.25,0.30))
    ctx.setFillColor(color(0.13,0.34,0.88)); ctx.addPath(tile); ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState(); ctx.addPath(tile); ctx.clip()
    let colors = [color(0.19,0.53,0.99), color(0.21,0.34,0.89), color(0.39,0.20,0.76)] as CFArray
    let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0,0.54,1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 100, y: 950), end: CGPoint(x: 950, y: 80), options: [.drawsBeforeStartLocation,.drawsAfterEndLocation])
    ctx.setStrokeColor(color(1,1,1,0.27)); ctx.setLineWidth(12); ctx.addPath(tile); ctx.strokePath()
    ctx.restoreGState()
    let shield = CGMutablePath()
    shield.move(to: CGPoint(x:512,y:785))
    shield.addQuadCurve(to: CGPoint(x:282,y:698), control: CGPoint(x:420,y:721))
    shield.addLine(to: CGPoint(x:282,y:508))
    shield.addCurve(to: CGPoint(x:512,y:252), control1: CGPoint(x:282,y:386), control2: CGPoint(x:406,y:292))
    shield.addCurve(to: CGPoint(x:742,y:508), control1: CGPoint(x:618,y:292), control2: CGPoint(x:742,y:386))
    shield.addLine(to: CGPoint(x:742,y:698))
    shield.addQuadCurve(to: CGPoint(x:512,y:785), control: CGPoint(x:604,y:721))
    shield.closeSubpath()
    ctx.setFillColor(color(1,1,1,0.12)); ctx.addPath(shield); ctx.fillPath()
    ctx.setStrokeColor(color(1,1,1,0.98)); ctx.setLineWidth(38); ctx.setLineJoin(.round)
    ctx.addPath(shield); ctx.strokePath()
    ctx.setLineWidth(52); ctx.setLineCap(.round)
    ctx.move(to: CGPoint(x:401,y:525)); ctx.addLine(to: CGPoint(x:480,y:446)); ctx.addLine(to: CGPoint(x:632,y:598)); ctx.strokePath()
    guard let image = ctx.makeImage(), let destination = CGImageDestinationCreateWithURL(folder.appendingPathComponent(name + ".png") as CFURL, UTType.png.identifier as CFString, 1, nil) else { fatalError("PNG destination") }
    CGImageDestinationAddImage(destination,image,nil)
    guard CGImageDestinationFinalize(destination) else { fatalError("PNG encode") }
}
