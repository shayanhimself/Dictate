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

/// The words in the pill, on one line that slides left so that the newest word is always visible.
struct LiveLine {
    struct Word {
        fileprivate(set) var text: String
        fileprivate(set) var width: CGFloat
        /// From the start of the line.
        fileprivate(set) var x: Glide
        /// When it starts to fade in.
        fileprivate(set) var start: TimeInterval

        func opacity(at time: TimeInterval) -> Double { min(1, max(0, (time - start) / LiveLine.fade)) }
    }

    private static let fade: TimeInterval = 0.25
    private static let slide: TimeInterval = 0.45
    /// Words of one update follow each other, but never so slowly that the next update overtakes them.
    private static let gap: TimeInterval = 0.09
    private static let longestWait: TimeInterval = 0.6

    private(set) var words: [Word] = []
    /// How far the line has moved to the left.
    private(set) var scroll = Glide(at: 0)
    /// Nothing moves after this.
    private(set) var end: TimeInterval = 0

    var text: String { words.map(\.text).joined(separator: " ") }

    /// Only new and corrected words fade in. The others stay, or move over.
    mutating func update(
        _ latest: [String], visibleWidth: CGFloat, spaceWidth: CGFloat, at time: TimeInterval, animated: Bool = true,
        measure: (String) -> CGFloat
    ) {
        let kept = zip(words, latest).prefix { Self.isSameWord($0.text, $1) }.count
        let keptAtEnd = zip(words.dropFirst(kept).reversed(), latest.dropFirst(kept).reversed())
            .prefix { Self.isSameWord($0.text, $1) }.count
        let newWords = kept..<(latest.count - keptAtEnd)

        var updated: [Word] = []
        updated.reserveCapacity(latest.count)
        var x: CGFloat = 0
        for (index, text) in latest.enumerated() {
            if newWords.contains(index) {
                updated.append(Word(text: text, width: measure(text), x: Glide(at: x), start: time - Self.fade))
            } else {
                var word = words[index < kept ? index : words.count - (latest.count - index)]
                if word.text != text { (word.text, word.width) = (text, measure(text)) }
                word.x.move(to: x, at: time, for: animated ? Self.fade : 0)
                end = max(end, word.x.end)
                updated.append(word)
            }
            x += updated[index].width + spaceWidth
        }
        scroll.move(to: max(0, x - spaceWidth - visibleWidth), at: time, for: animated ? Self.slide : 0)
        end = max(end, scroll.end)

        // New words that are already past the left edge must not hold up the visible ones.
        let visible = newWords.filter { updated[$0].x.target + updated[$0].width > scroll.target }
        if animated, !visible.isEmpty {
            let gap = min(Self.gap, Self.longestWait / Double(visible.count))
            for (position, index) in visible.enumerated() { updated[index].start = time + Double(position) * gap }
            end = max(end, time + Double(visible.count - 1) * gap + Self.fade)
        }
        words = updated
    }

    /// A change of only capitals or punctuation is not worth fading the word in again.
    private static func isSameWord(_ first: String, _ second: String) -> Bool {
        if first == second { return true }
        let letters = first.lowercased().filter { $0.isLetter || $0.isNumber }
        return !letters.isEmpty && letters == second.lowercased().filter { $0.isLetter || $0.isNumber }
    }
}
