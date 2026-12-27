import SwiftUI

struct PillColors {
    static let accent = Color(nsColor: .systemOrange)

    let pill, disc, line, text, soft, shadow: Color
    let accent = Self.accent

    init(_ scheme: ColorScheme) {
        if scheme == .dark {
            (pill, disc, line) = (Color(white: 0.157), Color(white: 0.216), Color(white: 0.235))
            (text, soft, shadow) = (Color(white: 0.95), Color(white: 0.65), .black.opacity(0.4))
        } else {
            (pill, disc, line) = (.white, Color(white: 0.945), .black.opacity(0.13))
            (text, soft, shadow) = (Color(white: 0.11), Color(white: 0.42), .black.opacity(0.14))
        }
    }
}
