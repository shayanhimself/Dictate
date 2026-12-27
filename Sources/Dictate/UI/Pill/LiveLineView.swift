import SwiftUI

/// Draws only the visible words, so a long dictation costs no more than a short one.
struct LiveLineView: View {
    let line: LiveLine
    let trailingSpace: CGFloat

    var body: some View {
        TimelineView(MovementSchedule(end: line.end)) { timeline in
            Canvas { context, size in
                draw(&context, size: size, at: timeline.date.timeIntervalSinceReferenceDate)
            }
        }
        .accessibilityLabel(line.text)
    }

    private func draw(_ context: inout GraphicsContext, size: CGSize, at time: TimeInterval) {
        let scroll = line.scroll.position(at: time)
        let right = size.width - trailingSpace
        context.clipToLayer { $0.fill(
            Path(CGRect(origin: .zero, size: size)),
            with: .linearGradient(
                .edgeFade(left: min(20, scroll), right: PillModel.textInset, width: right - 16),
                startPoint: CGPoint(x: 16, y: 0), endPoint: CGPoint(x: right, y: 0)))
        }
        for word in line.words.reversed() {
            let x = PillModel.textInset + word.x.position(at: time) - scroll
            guard x + word.width > 0 else { break }
            guard x < right else { continue }
            var wordContext = context
            wordContext.opacity = word.opacity(at: time)
            wordContext.draw(Text(word.text), at: CGPoint(x: x, y: size.height / 2), anchor: .leading)
        }
    }
}

/// 60 frames a second until a moment in time, then none.
private struct MovementSchedule: TimelineSchedule {
    let end: TimeInterval

    func entries(from start: Date, mode: TimelineScheduleMode) -> AnyIterator<Date> {
        var next: Date? = start
        return AnyIterator {
            guard let date = next else { return nil }
            next = date.timeIntervalSinceReferenceDate > end ? nil : date.addingTimeInterval(1.0 / 60)
            return date
        }
    }
}

/// The start of the finished text, with a soft shine passing over it.
struct FinishedLineView: View {
    let text: String
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let colors = PillColors(colorScheme)
        TimelineView(.animation(paused: reduceMotion)) { timeline in
            let phase = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.5) / 1.5
            let centre = reduceMotion ? 2 : 1.4 * phase - 0.2
            LinearGradient(
                colors: [colors.text, colors.soft, colors.text],
                startPoint: UnitPoint(x: centre - 0.2, y: 0.5), endPoint: UnitPoint(x: centre + 0.2, y: 0.5)
            )
            .mask(alignment: .leading) { Text(text).fixedSize().padding(.leading, PillModel.textInset) }
        }
        .mask {
            GeometryReader { proxy in
                let width = max(1, proxy.size.width - PillModel.height)
                LinearGradient(
                    gradient: .edgeFade(left: 0, right: PillModel.textInset, width: width),
                    startPoint: .leading, endPoint: .trailing
                )
                .frame(width: width)
            }
        }
    }
}

extension Gradient {
    /// A mask that fades out over a distance in points at the left and right.
    fileprivate static func edgeFade(left: CGFloat, right: CGFloat, width: CGFloat) -> Gradient {
        let width = max(1, width)
        let start = min(1, left / width)
        return Gradient(stops: [
            .init(color: left > 0 ? .clear : .black, location: 0),
            .init(color: .black, location: start),
            .init(color: .black, location: max(start, 1 - right / width)),
            .init(color: .clear, location: 1),
        ])
    }
}
