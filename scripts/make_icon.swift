// Draws the app icon. Run: swift scripts/make_icon.swift
import AppKit

let size = 1024
let canvas = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
NSGraphicsContext.current = NSGraphicsContext(cgContext: canvas, flipped: false)
let bounds = NSRect(x: 0, y: 0, width: size, height: size)

func color(_ hex: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: 1)
}

func shape(_ fill: Int, _ start: NSPoint, _ curves: [(NSPoint, NSPoint, NSPoint)]) {
    let path = NSBezierPath()
    path.move(to: start)
    for (a, b, end) in curves {
        path.curve(to: end, controlPoint1: a, controlPoint2: b)
    }
    path.close()
    color(fill).setFill()
    path.fill()
}

func p(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: x, y: 1024 - y) }

let forest = 0x186047
let leaf = 0x518532
let ivory = 0xFFFCED

color(ivory).setFill()
bounds.fill()

// The larger leaf curves around the smaller one, leaving a sliver of sky.
shape(leaf, p(765, 63), [
    (p(602, 209), p(300, 237), p(265, 465)),
    (p(505, 517), p(600, 608), p(547, 862)),
    (p(753, 827), p(925, 684), p(914, 481)),
    (p(907, 339), p(804, 188), p(765, 63))
])
shape(forest, p(72, 433), [
    (p(233, 534), p(590, 471), p(494, 857)),
    (p(475, 923), p(380, 949), p(289, 924)),
    (p(83, 866), p(159, 609), p(72, 433))
])

func stroke(_ points: NSPoint...) {
    let path = NSBezierPath()
    path.move(to: points[0])
    for point in points.dropFirst() { path.line(to: point) }
    path.lineWidth = 36
    path.lineCapStyle = .round
    path.lineJoinStyle = .round
    path.stroke()
}
color(ivory).setStroke()
canvas.saveGState()
canvas.translateBy(x: 638, y: 1024 - 445)
canvas.rotate(by: .pi / 19)
canvas.translateBy(x: -310, y: -(1024 - 453))
stroke(p(232, 304), p(282, 304))
stroke(p(180, 364), p(334, 364))
let ring = NSBezierPath(ovalIn: NSRect(x: 202, y: size - 507, width: 110, height: 92))
ring.lineWidth = 34
ring.stroke()
stroke(p(395, 304), p(395, 500))
stroke(p(395, 394), p(441, 394))
stroke(p(240, 556), p(240, 598), p(366, 598))
canvas.restoreGState()

canvas.saveGState()
canvas.translateBy(x: 333, y: 1024 - 726)
canvas.rotate(by: .pi / 25)
canvas.scaleBy(x: 0.83, y: 0.83)
canvas.translateBy(x: -720, y: -(1024 - 548))
stroke(p(677, 453), p(592, 453), p(592, 642), p(677, 642))
stroke(p(592, 547), p(664, 547))
stroke(p(740, 642), p(740, 453), p(848, 642), p(848, 453))
canvas.restoreGState()
let url = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "App/Assets.xcassets/AppIcon.appiconset/icon.png")
let rep = NSBitmapImageRep(cgImage: canvas.makeImage()!)
try rep.representation(using: .png, properties: [:])!.write(to: url)
print("wrote \(url.path)")
