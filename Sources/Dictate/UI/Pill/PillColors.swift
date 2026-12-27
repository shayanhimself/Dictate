import SwiftUI

/// Orange on dark navy, or a darker orange on light blue.
struct PillColors {
    private static let navy = NSColor(hex: 0x1A2130)
    private static let lightBlue = NSColor(hex: 0xE7EFFE)

    /// Follows light and dark mode by itself, so AppKit can use it too.
    static let accent = NSColor(name: nil) { appearance in
        NSColor(hex: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? 0xFF9239 : 0xED6900)
    }

    let pill, disc, line, text, soft, shadow: Color
    let accent = Color(nsColor: Self.accent)

    init(_ scheme: ColorScheme) {
        let navy = Color(nsColor: Self.navy)
        let lightBlue = Color(nsColor: Self.lightBlue)
        if scheme == .dark {
            (pill, disc, line) = (navy, Color(nsColor: NSColor(hex: 0x2A3347)), Color(nsColor: NSColor(hex: 0x343E54)))
            (text, soft, shadow) = (lightBlue, Color(nsColor: NSColor(hex: 0x9CA7BF)), .black.opacity(0.4))
        } else {
            (pill, disc, line) = (lightBlue, Color(nsColor: NSColor(hex: 0xF6F9FF)), navy.opacity(0.13))
            (text, soft, shadow) = (navy, Color(nsColor: NSColor(hex: 0x566078)), .black.opacity(0.14))
        }
    }
}

extension NSColor {
    /// - Parameter hex: red, green and blue, as in `0xFF9239`.
    fileprivate convenience init(hex: UInt32) {
        func part(_ shift: UInt32) -> CGFloat { CGFloat((hex >> shift) & 0xFF) / 255 }
        self.init(srgbRed: part(16), green: part(8), blue: part(0), alpha: 1)
    }
}
