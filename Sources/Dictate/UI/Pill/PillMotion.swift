import SwiftUI

/// Durations in seconds.
enum PillMotion {
    static let appear = 0.2
    static let leave = 0.2
    /// One content blurs out, then the next one comes in.
    static let swap = 0.13
    static let halo = 1.2
    /// From the release of the key until the pill may shrink, so that the halo is seen.
    static let closing: TimeInterval = 0.95
    static let resize = Animation.spring(response: 0.32, dampingFraction: 0.8)
}
