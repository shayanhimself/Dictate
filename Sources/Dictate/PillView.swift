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

/// The content of the small pill: how the dictation ended, or why it could not start.
struct PillNote: View {
    let state: PillState
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let colors = PillColors(colorScheme)
        HStack(spacing: 8) {
            switch state {
            case .pasted:
                Image(systemName: "checkmark").foregroundStyle(colors.accent)
                Text("Pasted")
            case .copied:
                Image(systemName: "doc.on.doc").foregroundStyle(colors.accent)
                Text("Copied. Press")
                HStack(spacing: 4) {
                    key("⌘")
                    key("V")
                }
                Text("to paste")
            case .message(let text):
                Text(text).truncationMode(.tail)
            case .hidden, .listening, .transcribing:
                EmptyView()
            }
        }
        .font(Font(PillModel.font))
        .lineLimit(1)
    }

    private func key(_ name: String) -> some View {
        let colors = PillColors(colorScheme)
        return Text(name)
            .font(.system(size: 12))
            .foregroundStyle(colors.soft)
            .frame(minWidth: 19, minHeight: 18)
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(colors.line, lineWidth: 0.5))
    }
}

/// Draws only the visible words, so a long dictation costs no more than a short one.
private struct LiveLineView: View {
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
private struct FinishedLineView: View {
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

/// Five bars in a small circle: the voice while listening, a slow wave while transcribing.
private struct VoiceBars: View {
    @ObservedObject var voice: VoiceLevel
    let isListening: Bool
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let colors = PillColors(colorScheme)
        Circle().fill(colors.disc).frame(width: 28, height: 28).overlay {
            if reduceMotion {
                Image(systemName: isListening ? "mic.fill" : "ellipsis")
                    .font(.system(size: 12))
                    .foregroundStyle(colors.accent)
            } else {
                BarLayers(levels: isListening ? voice.recent : nil)
            }
        }
    }
}

/// The bars as Core Animation layers. They move all the time, and this way macOS animates them
/// without any work in the app.
private struct BarLayers: NSViewRepresentable {
    /// Newest first, or nil for the wave.
    let levels: [Float]?

    func makeNSView(context: Context) -> BarsView { BarsView() }
    func updateNSView(_ view: BarsView, context: Context) { view.show(levels) }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: BarsView, context: Context) -> CGSize? {
        BarsView.size
    }
}

private final class BarsView: NSView {
    private static let weights: [CGFloat] = [0.55, 0.8, 1, 0.8, 0.55]
    private static let barWidth: CGFloat = 2
    private static let gap: CGFloat = 1.7
    private static let minimumHeight: CGFloat = 2.7
    static let size = CGSize(width: 5 * barWidth + 4 * gap, height: 16)

    private let bars = weights.map { _ in CALayer() }
    private var isWaving = false

    init() {
        super.init(frame: CGRect(origin: .zero, size: Self.size))
        wantsLayer = true
        for (index, bar) in bars.enumerated() {
            bar.bounds.size = CGSize(width: Self.barWidth, height: Self.minimumHeight)
            bar.position = CGPoint(
                x: Self.barWidth / 2 + CGFloat(index) * (Self.barWidth + Self.gap), y: Self.size.height / 2)
            bar.cornerRadius = Self.barWidth / 2
            layer?.addSublayer(bar)
        }
    }

    required init?(coder: NSCoder) { nil }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColor()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateColor()
    }

    private func updateColor() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            for bar in bars { bar.backgroundColor = NSColor.systemOrange.cgColor }
        }
    }

    func show(_ levels: [Float]?) {
        guard let levels else {
            startWave()
            return
        }
        isWaving = false
        CATransaction.begin()
        // A little longer than the time between two levels, so the movement never stops in between.
        CATransaction.setAnimationDuration(0.09)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .linear))
        for (index, bar) in bars.enumerated() {
            bar.removeAnimation(forKey: "wave")
            // The newest sound is in the middle and moves outwards.
            bar.bounds.size.height = Self.height(Self.weights[index] * CGFloat(levels[abs(index - 2)]))
        }
        CATransaction.commit()
    }

    private func startWave() {
        guard !isWaving else { return }
        isWaving = true
        for (index, bar) in bars.enumerated() {
            let wave = CABasicAnimation(keyPath: "bounds.size.height")
            wave.fromValue = Self.height(0.05)
            wave.toValue = Self.height(0.55)
            wave.duration = 0.52
            wave.autoreverses = true
            wave.repeatCount = .infinity
            wave.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            wave.timeOffset = 1.04 - Double(index) * 0.15
            bar.add(wave, forKey: "wave")
        }
    }

    private static func height(_ level: CGFloat) -> CGFloat {
        minimumHeight + (size.height - minimumHeight) * min(1, max(0, level))
    }
}

/// Light that blooms around the pill once, at both ends, and flows along its edge as it fades.
private struct Halo: View {
    @ViewState private var progress = 0.0

    var body: some View {
        HaloFrame(progress: progress)
            .onAppear { withAnimation(.linear(duration: PillMotion.halo)) { progress = 1 } }
            .accessibilityHidden(true)
    }
}

/// The halo at one moment, from 0 to 1.
struct HaloFrame: View, @MainActor Animatable {
    var progress: Double
    @Environment(\.colorScheme) private var colorScheme

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        ZStack {
            layer(spread: 11, blur: 12, peak: colorScheme == .dark ? 0.34 : 0.45)
            layer(spread: 3, blur: 5, peak: colorScheme == .dark ? 0.34 : 0.42)
        }
    }

    private func layer(spread: CGFloat, blur: CGFloat, peak: Double) -> some View {
        // The gradient is round, then stretched to the pill, so its light moves evenly along the edge.
        Color.clear
            .overlay {
                Rectangle()
                    .fill(AngularGradient(gradient: Self.gradient, center: .center, angle: .degrees(104 * progress)))
                    .frame(width: 100, height: 100)
                    .scaleEffect(x: 4.4, y: 0.8)
            }
            .clipShape(RoundedRectangle(cornerRadius: PillModel.height / 2 + spread))
            .padding(-spread)
            .blur(radius: blur)
            .opacity(peak * brightness)
    }

    private var brightness: Double {
        let fadeIn = min(1, progress / 0.18)
        let fadeOut = min(1, (1 - progress) / 0.22)
        return UnitCurve.easeOut.value(at: fadeIn) * UnitCurve.easeInOut.value(at: fadeOut)
    }

    /// Bell-shaped around both ends, and never quite dark between them, so that no edge can be seen.
    private static let gradient = Gradient(
        stops: stride(from: 0.0, through: 360, by: 8).map { angle in
            let distance = min(angle, abs(angle - 180), 360 - angle)
            let brightness = 0.07 + 0.93 * exp(-pow(distance / 23, 2))
            return Gradient.Stop(color: PillColors.accent.opacity(brightness), location: angle / 360)
        })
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

private struct PillColors {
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
