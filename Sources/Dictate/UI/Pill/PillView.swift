import SwiftUI

/// Follows the approved design in specs/design/pill.html.
struct PillView: View {
    /// Room for the shadow and the halo.
    static let margin: CGFloat = 40

    @ObservedObject var model: PillModel

    var body: some View {
        ZStack {
            if model.state != .hidden {
                Pill(model: model).id(model.appearance)
            }
        }
        .padding(.bottom, Self.margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }
}

/// One appearance of the pill, from rising to fading out.
private struct Pill: View {
    @ObservedObject var model: PillModel
    @ViewState private var hasAppeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let colors = PillColors(colorScheme)
        ZStack {
            if model.releases > 0, !reduceMotion {
                Halo()
                    .id(model.releases)
                    .animation(.easeOut(duration: PillMotion.leave)) { $0.opacity(isNote ? 0 : 1) }
            }
            ZStack {
                voice
                PillNote(state: model.state)
                    .animation(swap.delay(isNote ? PillMotion.swap : 0)) {
                        $0.opacity(isNote ? 1 : 0).blur(radius: isNote ? 0 : 5)
                    }
                    .padding(.horizontal, 16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(colors.pill)
            .clipShape(shape)
            .overlay(shape.strokeBorder(colors.line, lineWidth: 0.5))
            .background(shape.fill(colors.pill).shadow(color: colors.shadow, radius: 11, y: 6))
        }
        .frame(width: model.size.width, height: model.size.height)
        // A fixed area inside the animation keeps the pill centred while it changes size.
        .frame(width: PillModel.width, height: PillModel.height, alignment: .bottom)
        .animation(reduceMotion ? nil : PillMotion.resize, value: model.size)
        .foregroundStyle(colors.text)
        .font(Font(PillModel.font))
        .lineLimit(1)
        .scaleEffect(reduceMotion ? 1 : model.isLeaving ? 0.96 : hasAppeared ? 1 : 0.92)
        .offset(y: hasAppeared || reduceMotion ? 0 : 10)
        .blur(radius: model.isLeaving && !reduceMotion ? 5 : 0)
        .opacity(hasAppeared && !model.isLeaving ? 1 : 0)
        .animation(.easeOut(duration: PillMotion.appear), value: hasAppeared)
        .animation(.easeOut(duration: PillMotion.leave), value: model.isLeaving)
        .onAppear { hasAppeared = true }
        .accessibilityElement(children: .combine)
    }

    private var isNote: Bool { model.state.isNote }
    private var swap: Animation { .easeOut(duration: PillMotion.swap) }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: PillModel.height / 2) }

    private var voice: some View {
        ZStack(alignment: .leading) {
            LiveLineView(line: model.line, trailingSpace: PillModel.trailingSpace(for: time))
                .animation(.easeOut(duration: 0.2)) { $0.opacity(model.state.isListening ? 1 : 0) }
            if !model.state.isListening {
                FinishedLineView(text: String(model.line.text.prefix(100)))
                    .transition(.opacity.animation(.easeOut(duration: 0.2)))
            }
            if let hint {
                Text(hint)
                    .fixedSize()
                    .foregroundStyle(PillColors(colorScheme).soft)
                    .padding(.leading, PillModel.textInset)
                    .transition(.opacity.animation(.easeOut(duration: 0.2)))
            }
            HStack(spacing: 12) {
                if let time {
                    timeLabel(time)
                        .fixedSize()
                        .transition(.opacity.animation(.easeOut(duration: 0.2)))
                }
                VoiceBars(voice: model.voice, isListening: model.state.isListening)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .animation(swap) { $0.opacity(isNote ? 0 : 1).blur(radius: isNote ? 5 : 0) }
    }

    private var time: PillState.Time? {
        if case .listening(_, let time, _) = model.state { time } else { nil }
    }

    private var hint: String? {
        guard case .listening(let key?, _, _) = model.state, model.line.words.isEmpty else { return nil }
        return PillModel.hint(for: key)
    }

    private func timeLabel(_ time: PillState.Time) -> some View {
        let colors = PillColors(colorScheme)
        let (text, color) =
            switch time {
            case .elapsed(let seconds): (Self.clock(seconds), colors.soft)
            case .remaining(let seconds): ("\(Self.clock(seconds)) left", colors.accent)
            }
        return Text(text).font(.system(size: 12)).monospacedDigit().foregroundStyle(color)
    }

    private static func clock(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
