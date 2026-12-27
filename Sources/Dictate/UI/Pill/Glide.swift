import Foundation

/// A position that moves to its target and slows down on the way.
struct Glide {
    private(set) var target: CGFloat
    private var origin: CGFloat
    private var start: TimeInterval = 0
    private var duration: TimeInterval = 0

    init(at position: CGFloat) { (target, origin) = (position, position) }

    var end: TimeInterval { start + duration }

    func position(at time: TimeInterval) -> CGFloat {
        guard duration > 0, time < end else { return target }
        let left = 1 - max(0, time - start) / duration
        return target + (origin - target) * left * left * left
    }

    mutating func move(to newTarget: CGFloat, at time: TimeInterval, for newDuration: TimeInterval) {
        guard newTarget != target else { return }
        origin = position(at: time)
        (target, start, duration) = (newTarget, time, newDuration)
    }
}
