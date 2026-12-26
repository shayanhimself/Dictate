import SwiftUI

enum PillState: Equatable {
    /// In whole seconds.
    enum Time: Equatable { case elapsed(Int), remaining(Int) }

    static let copiedText = "Copied. Press ⌘V to paste"

    case hidden
    /// `finishKey` is the key to tap in hands-free mode, or nil during a hold.
    /// `text` is nil when live text is off.
    case listening(finishKey: DictateKey?, time: Time?, text: PreviewText?)
    case transcribing
    case copied
    case message(String)
}

@MainActor
final class PillModel: ObservableObject {
    static let barCount = 4

    @Published var state = PillState.hidden
    /// Recent loudness, oldest first, each from 0 to 1.
    @Published private(set) var levels = [Float](repeating: 0, count: barCount)

    func add(level: Float) {
        // Fall gradually, because loudness arrives less often than the bars are drawn.
        levels = levels.dropFirst() + [max(level, (levels.last ?? 0) * 0.8)]
    }

    func clearLevels() { levels = [Float](repeating: 0, count: Self.barCount) }
}

/// Follows the approved design in specs/design/pill.html.
struct PillView: View {
    /// With live text. Without, the pill is only as wide as it needs to be.
    static let width: CGFloat = 440
    private static let lineHeight: CGFloat = 22
    private static let font = NSFont.systemFont(ofSize: 14)
    private static let lineSpacing = lineHeight - NSLayoutManager().defaultLineHeight(for: font)

    @ObservedObject var model: PillModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        content
            .font(Font(Self.font))
            .foregroundStyle(textColor)
            .lineLimit(1)
            .frame(minHeight: Self.lineHeight)
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .background(shape.fill(isDark ? Color(white: 0.19) : .white))
            .overlay(shape.strokeBorder((isDark ? Color.white : .black).opacity(0.16), lineWidth: 0.5))
            .frame(maxWidth: Self.width)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var content: some View {
        switch model.state {
        case .hidden:
            EmptyView()
        case .listening(let finishKey, let time, let text):
            HStack(spacing: 12) {
                bars
                if let text, !text.isEmpty {
                    liveText(text)
                    VStack(alignment: .trailing, spacing: 3) {
                        if let time { timeLabel(time) }
                        if let finishKey { Text("Tap \(finishKey.name) to finish") }
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(softColor)
                    .fixedSize()
                } else {
                    if text != nil { Text("Listening").foregroundStyle(softColor) }
                    if let time { timeLabel(time).foregroundStyle(softColor) }
                    if let finishKey { Text("Tap \(finishKey.name) to finish").foregroundStyle(softColor) }
                }
            }
        case .transcribing:
            HStack(spacing: 12) {
                if reduceMotion {
                    Image(systemName: "ellipsis")
                } else {
                    ProgressView().controlSize(.small)
                }
                Text("Transcribing")
            }
        case .copied:
            HStack(spacing: 12) {
                Image(systemName: "doc.on.doc")
                Text(PillState.copiedText)
            }
        case .message(let text):
            Text(text).truncationMode(.tail)
        }
    }

    private func liveText(_ text: PreviewText) -> some View {
        let separator = text.settled.isEmpty || text.pending.isEmpty ? "" : " "
        return LastLines(maximumHeight: 2 * Self.lineHeight) {
            (Text(text.settled + separator) + Text(text.pending).foregroundColor(softColor))
                .lineLimit(nil)
                .lineSpacing(Self.lineSpacing)
                .padding(.vertical, Self.lineSpacing / 2)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .clipped()
    }

    @ViewBuilder private var bars: some View {
        if reduceMotion {
            Image(systemName: "mic.fill").foregroundStyle(accent)
        } else {
            HStack(spacing: 3) {
                ForEach(model.levels.indices, id: \.self) { index in
                    Capsule()
                        .fill(accent)
                        .frame(width: 3, height: 5 + 11 * CGFloat(model.levels[index]))
                }
            }
            .frame(height: Self.lineHeight)
        }
    }

    private func timeLabel(_ time: PillState.Time) -> Text {
        switch time {
        case .elapsed(let seconds): Text(Self.clock(seconds)).monospacedDigit()
        case .remaining(let seconds):
            Text("\(Self.clock(seconds)) left").monospacedDigit().foregroundColor(accent)
        }
    }

    private static func clock(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 22) }
    private var isDark: Bool { colorScheme == .dark }
    private var accent: Color { Color(nsColor: .systemOrange) }
    private var textColor: Color { isDark ? Color(white: 0.95) : Color(white: 0.11) }
    private var softColor: Color { isDark ? Color(white: 0.65) : Color(white: 0.42) }
}

/// Shows the end of a tall view: as high as its content, up to a limit, with the top cut off.
private struct LastLines: Layout {
    let maximumHeight: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = subviews[0].sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        return CGSize(width: size.width, height: min(size.height, maximumHeight))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(
            at: CGPoint(x: bounds.minX, y: bounds.maxY), anchor: .bottomLeading,
            proposal: ProposedViewSize(width: bounds.width, height: nil))
    }
}
