import AppKit

/// The app icon as a menu-bar symbol: a text cursor with the voice on both sides.
enum MenuBarIcon {
    /// The voice is quiet: only dots next to the cursor.
    static let ready = image(barHeights: [2, 2])
    static let listening = image(barHeights: [9, 4])

    private static let size = NSSize(width: 18, height: 18)
    private static let barWidth: CGFloat = 2
    /// From the middle of the cursor to the middle of each bar.
    private static let barDistances: [CGFloat] = [4, 7.5]

    /// - Parameter barHeights: from the cursor outwards.
    private static func image(barHeights: [CGFloat]) -> NSImage {
        let image = NSImage(size: size, flipped: false) { bounds in
            NSColor.black.set()
            for (distance, height) in zip(barDistances, barHeights) {
                for x in [bounds.midX - distance, bounds.midX + distance] {
                    let bar = NSRect(x: x - barWidth / 2, y: bounds.midY - height / 2, width: barWidth, height: height)
                    NSBezierPath(roundedRect: bar, xRadius: barWidth / 2, yRadius: barWidth / 2).fill()
                }
            }
            let cursor = NSBezierPath()
            cursor.lineWidth = 1.5
            cursor.lineCapStyle = .round
            cursor.move(to: NSPoint(x: bounds.midX, y: bounds.midY - 6.75))
            cursor.line(to: NSPoint(x: bounds.midX, y: bounds.midY + 6.75))
            for y in [bounds.midY - 6.75, bounds.midY + 6.75] {
                cursor.move(to: NSPoint(x: bounds.midX - 2.25, y: y))
                cursor.line(to: NSPoint(x: bounds.midX + 2.25, y: y))
            }
            cursor.stroke()
            return true
        }
        // macOS colors it to suit the menu bar.
        image.isTemplate = true
        return image
    }
}
