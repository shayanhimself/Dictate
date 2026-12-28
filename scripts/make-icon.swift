// Draws the app icon and writes Support/AppIcon.icns. Run it again after changing the drawing:
//   swift scripts/make-icon.swift
//
// The icon is a text cursor with the voice on both sides: what you say appears where the cursor is.
// Measures are on Apple's 1024-point grid. The sides of every line fall on multiples of 32, so that
// they stay sharp down to 32 pixels.
import AppKit
import SwiftUI

let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    func part(_ shift: UInt32) -> CGFloat { CGFloat((hex >> shift) & 0xFF) / 255 }
    return CGColor(srgbRed: part(16), green: part(8), blue: part(0), alpha: alpha)
}

func gradient(_ colors: [CGColor]) -> CGGradient {
    CGGradient(colorsSpace: sRGB, colors: colors as CFArray, locations: nil)!
}

extension CGContext {
    /// Fills a path with a gradient from its top to its bottom.
    func fill(_ path: CGPath, top: CGColor, bottom: CGColor) {
        let box = path.boundingBoxOfPath
        saveGState()
        addPath(path)
        clip()
        drawLinearGradient(
            gradient([top, bottom]), start: CGPoint(x: 0, y: box.maxY), end: CGPoint(x: 0, y: box.minY), options: [])
        restoreGState()
    }
}

struct Artwork {
    var barWidth: CGFloat = 64
    var cursorWidth: CGFloat = 64
    var cursorHeight: CGFloat = 528
    /// How far the ends of the cursor reach to each side, up to the middle of the line.
    var cursorReach: CGFloat = 96
    /// How far from its ends the cursor starts to open.
    var cursorBend: CGFloat = 40
    /// Distance from the middle, and height.
    var bars: [(distance: CGFloat, height: CGFloat)] = [(160, 320), (288, 128)]

    static let regular = Artwork()
    /// Whole pixels at 16 pixels, where the regular drawing would blur.
    static let tiny = Artwork(
        barWidth: 64, cursorWidth: 128, cursorHeight: 640, cursorReach: 64, cursorBend: 0, bars: [(160, 384), (288, 128)])

    private static let middle: CGFloat = 512
    private static let tile = RoundedRectangle(cornerRadius: 185.4, style: .continuous)
        .path(in: CGRect(x: 100, y: 100, width: 824, height: 824)).cgPath

    func draw(in context: CGContext) {
        context.saveGState()
        context.setShadow(
            offset: CGSize(width: 0, height: -10 * context.ctm.a), blur: 20 * context.ctm.a, color: color(0, 0.3))
        context.addPath(Self.tile)
        context.setFillColor(color(0x1A2130))
        context.fillPath()
        context.restoreGState()
        context.fill(Self.tile, top: color(0x34415E), bottom: color(0x131926))

        // The same warm light as around the pill.
        context.saveGState()
        context.addPath(Self.tile)
        context.clip()
        let center = CGPoint(x: Self.middle, y: Self.middle)
        context.drawRadialGradient(
            gradient([color(0xFF9239, 0.16), color(0xFF9239, 0.06), color(0xFF9239, 0)]),
            startCenter: center, startRadius: 0, endCenter: center, endRadius: 430, options: [])
        context.restoreGState()

        for bar in bars {
            for side in [-1.0, 1.0] {
                let frame = CGRect(
                    x: Self.middle + side * bar.distance - barWidth / 2, y: Self.middle - bar.height / 2,
                    width: barWidth, height: bar.height)
                let path = CGPath(
                    roundedRect: frame, cornerWidth: barWidth / 2, cornerHeight: barWidth / 2, transform: nil)
                context.fill(path, top: color(0xFFB36B), bottom: color(0xF67A14))
            }
        }
        context.fill(cursor, top: color(0xFFFFFF), bottom: color(0xDCE7FC))
    }

    private var cursor: CGPath {
        let line = CGMutablePath()
        let end = cursorHeight / 2 - cursorWidth / 2
        for side in [-1.0, 1.0] {
            for half in [-1.0, 1.0] {
                line.move(to: CGPoint(x: Self.middle, y: Self.middle))
                line.addLine(to: CGPoint(x: Self.middle, y: Self.middle + half * (end - cursorBend)))
                line.addQuadCurve(
                    to: CGPoint(x: Self.middle + side * cursorReach, y: Self.middle + half * end),
                    control: CGPoint(x: Self.middle, y: Self.middle + half * end))
            }
        }
        return line.copy(strokingWithWidth: cursorWidth, lineCap: .round, lineJoin: .round, miterLimit: 1)
    }
}

func png(pixels: Int) -> Data {
    let context = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: sRGB,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    (pixels <= 16 ? Artwork.tiny : .regular).draw(in: context)
    return NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
}

let support = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Support")
let iconset = FileManager.default.temporaryDirectory.appending(path: "Dictate-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: iconset) }
for points in [16, 32, 128, 256, 512] {
    try png(pixels: points).write(to: iconset.appending(path: "icon_\(points)x\(points).png"))
    try png(pixels: points * 2).write(to: iconset.appending(path: "icon_\(points)x\(points)@2x.png"))
}

let icon = support.appending(path: "AppIcon.icns")
let iconutil = try Process.run(
    URL(filePath: "/usr/bin/iconutil"), arguments: ["-c", "icns", iconset.path, "-o", icon.path])
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else { fatalError("iconutil could not write \(icon.path)") }
print("Wrote \(icon.path)")
