import AppKit
import Foundation

let rootURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let buildURL = rootURL.appendingPathComponent(".build", isDirectory: true)
let iconsetURL = buildURL.appendingPathComponent("AppIcon.iconset", isDirectory: true)
let outputURL = rootURL.appendingPathComponent("Support/AppIcon.icns")

try FileManager.default.createDirectory(at: iconsetURL, withIntermediateDirectories: true)
try FileManager.default.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)

struct IconImage {
    let fileName: String
    let pixels: Int
}

let images = [
    IconImage(fileName: "icon_16x16.png", pixels: 16),
    IconImage(fileName: "icon_16x16@2x.png", pixels: 32),
    IconImage(fileName: "icon_32x32.png", pixels: 32),
    IconImage(fileName: "icon_32x32@2x.png", pixels: 64),
    IconImage(fileName: "icon_128x128.png", pixels: 128),
    IconImage(fileName: "icon_128x128@2x.png", pixels: 256),
    IconImage(fileName: "icon_256x256.png", pixels: 256),
    IconImage(fileName: "icon_256x256@2x.png", pixels: 512),
    IconImage(fileName: "icon_512x512.png", pixels: 512),
    IconImage(fileName: "icon_512x512@2x.png", pixels: 1024)
]

for image in images {
    let nsImage = drawIcon(size: image.pixels)
    guard let tiff = nsImage.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiff),
          let png = bitmap.representation(using: .png, properties: [:]) else {
        fatalError("Could not render \(image.fileName)")
    }
    try png.write(to: iconsetURL.appendingPathComponent(image.fileName), options: [.atomic])
}

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconsetURL.path, "-o", outputURL.path]
try process.run()
process.waitUntilExit()

guard process.terminationStatus == 0 else {
    fatalError("iconutil failed")
}

func drawIcon(size: Int) -> NSImage {
    let dimension = CGFloat(size)
    let image = NSImage(size: NSSize(width: dimension, height: dimension))
    image.lockFocus()
    defer { image.unlockFocus() }

    let rect = NSRect(x: 0, y: 0, width: dimension, height: dimension)
    NSColor.clear.setFill()
    rect.fill()

    let scale = dimension / 1024
    let cornerRadius = 220 * scale
    let backgroundRect = rect.insetBy(dx: 54 * scale, dy: 54 * scale)
    let backgroundPath = NSBezierPath(roundedRect: backgroundRect, xRadius: cornerRadius, yRadius: cornerRadius)

    let gradient = NSGradient(colors: [
        NSColor(calibratedRed: 0.08, green: 0.24, blue: 0.42, alpha: 1),
        NSColor(calibratedRed: 0.11, green: 0.51, blue: 0.60, alpha: 1),
        NSColor(calibratedRed: 0.96, green: 0.72, blue: 0.30, alpha: 1)
    ])
    gradient?.draw(in: backgroundPath, angle: 45)

    NSColor(calibratedWhite: 1, alpha: 0.17).setStroke()
    backgroundPath.lineWidth = 18 * scale
    backgroundPath.stroke()

    drawBook(in: rect, scale: scale)
    drawSpeaker(in: rect, scale: scale)
    drawSoundWaves(in: rect, scale: scale)
    drawSpark(in: rect, scale: scale)

    return image
}

func drawBook(in rect: NSRect, scale: CGFloat) {
    let bookRect = NSRect(x: 215 * scale, y: 270 * scale, width: 360 * scale, height: 445 * scale)
    let leftPage = NSBezierPath(roundedRect: NSRect(x: bookRect.minX, y: bookRect.minY, width: bookRect.width / 2, height: bookRect.height), xRadius: 34 * scale, yRadius: 34 * scale)
    let rightPage = NSBezierPath(roundedRect: NSRect(x: bookRect.midX, y: bookRect.minY, width: bookRect.width / 2, height: bookRect.height), xRadius: 34 * scale, yRadius: 34 * scale)

    NSColor(calibratedWhite: 1, alpha: 0.95).setFill()
    leftPage.fill()
    rightPage.fill()

    NSColor(calibratedRed: 0.06, green: 0.20, blue: 0.33, alpha: 0.88).setStroke()
    leftPage.lineWidth = 12 * scale
    rightPage.lineWidth = 12 * scale
    leftPage.stroke()
    rightPage.stroke()

    let spine = NSBezierPath()
    spine.move(to: NSPoint(x: bookRect.midX, y: bookRect.minY + 24 * scale))
    spine.line(to: NSPoint(x: bookRect.midX, y: bookRect.maxY - 24 * scale))
    spine.lineWidth = 9 * scale
    spine.stroke()

    NSColor(calibratedRed: 0.08, green: 0.24, blue: 0.42, alpha: 0.45).setStroke()
    for offset in [95, 170, 245] {
        let line = NSBezierPath()
        line.move(to: NSPoint(x: bookRect.minX + 55 * scale, y: bookRect.maxY - CGFloat(offset) * scale))
        line.line(to: NSPoint(x: bookRect.midX - 44 * scale, y: bookRect.maxY - CGFloat(offset + 12) * scale))
        line.lineWidth = 10 * scale
        line.lineCapStyle = .round
        line.stroke()
    }
}

func drawSpeaker(in rect: NSRect, scale: CGFloat) {
    let speaker = NSBezierPath()
    speaker.move(to: NSPoint(x: 582 * scale, y: 433 * scale))
    speaker.line(to: NSPoint(x: 680 * scale, y: 433 * scale))
    speaker.line(to: NSPoint(x: 805 * scale, y: 335 * scale))
    speaker.line(to: NSPoint(x: 805 * scale, y: 690 * scale))
    speaker.line(to: NSPoint(x: 680 * scale, y: 592 * scale))
    speaker.line(to: NSPoint(x: 582 * scale, y: 592 * scale))
    speaker.close()

    NSColor(calibratedRed: 0.05, green: 0.18, blue: 0.31, alpha: 0.94).setFill()
    speaker.fill()
    NSColor(calibratedWhite: 1, alpha: 0.72).setStroke()
    speaker.lineWidth = 12 * scale
    speaker.stroke()
}

func drawSoundWaves(in rect: NSRect, scale: CGFloat) {
    NSColor(calibratedWhite: 1, alpha: 0.92).setStroke()
    for (index, radius) in [88, 145].enumerated() {
        let waveRect = NSRect(
            x: (742 - CGFloat(radius) / 2) * scale,
            y: (512 - CGFloat(radius)) * scale,
            width: CGFloat(radius) * scale,
            height: CGFloat(radius) * 2 * scale
        )
        let path = NSBezierPath()
        path.appendArc(
            withCenter: NSPoint(x: 742 * scale, y: 512 * scale),
            radius: CGFloat(radius) * scale,
            startAngle: -47,
            endAngle: 47
        )
        path.lineWidth = CGFloat(index == 0 ? 18 : 15) * scale
        path.lineCapStyle = .round
        path.stroke()
        _ = waveRect
    }
}

func drawSpark(in rect: NSRect, scale: CGFloat) {
    let center = NSPoint(x: 690 * scale, y: 725 * scale)
    let spark = NSBezierPath()
    spark.move(to: NSPoint(x: center.x, y: center.y + 72 * scale))
    spark.curve(to: NSPoint(x: center.x + 28 * scale, y: center.y + 18 * scale), controlPoint1: NSPoint(x: center.x + 8 * scale, y: center.y + 45 * scale), controlPoint2: NSPoint(x: center.x + 13 * scale, y: center.y + 28 * scale))
    spark.curve(to: NSPoint(x: center.x + 86 * scale, y: center.y), controlPoint1: NSPoint(x: center.x + 48 * scale, y: center.y + 9 * scale), controlPoint2: NSPoint(x: center.x + 65 * scale, y: center.y + 4 * scale))
    spark.curve(to: NSPoint(x: center.x + 28 * scale, y: center.y - 18 * scale), controlPoint1: NSPoint(x: center.x + 62 * scale, y: center.y - 4 * scale), controlPoint2: NSPoint(x: center.x + 46 * scale, y: center.y - 9 * scale))
    spark.curve(to: NSPoint(x: center.x, y: center.y - 72 * scale), controlPoint1: NSPoint(x: center.x + 13 * scale, y: center.y - 28 * scale), controlPoint2: NSPoint(x: center.x + 8 * scale, y: center.y - 45 * scale))
    spark.curve(to: NSPoint(x: center.x - 28 * scale, y: center.y - 18 * scale), controlPoint1: NSPoint(x: center.x - 8 * scale, y: center.y - 45 * scale), controlPoint2: NSPoint(x: center.x - 13 * scale, y: center.y - 28 * scale))
    spark.curve(to: NSPoint(x: center.x - 86 * scale, y: center.y), controlPoint1: NSPoint(x: center.x - 48 * scale, y: center.y - 9 * scale), controlPoint2: NSPoint(x: center.x - 65 * scale, y: center.y - 4 * scale))
    spark.curve(to: NSPoint(x: center.x - 28 * scale, y: center.y + 18 * scale), controlPoint1: NSPoint(x: center.x - 62 * scale, y: center.y + 4 * scale), controlPoint2: NSPoint(x: center.x - 46 * scale, y: center.y + 9 * scale))
    spark.curve(to: NSPoint(x: center.x, y: center.y + 72 * scale), controlPoint1: NSPoint(x: center.x - 13 * scale, y: center.y + 28 * scale), controlPoint2: NSPoint(x: center.x - 8 * scale, y: center.y + 45 * scale))
    spark.close()

    NSColor(calibratedRed: 1.0, green: 0.84, blue: 0.34, alpha: 0.96).setFill()
    spark.fill()
}
