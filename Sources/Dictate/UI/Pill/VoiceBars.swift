import SwiftUI

/// Five bars in a small circle: the voice while listening, a slow wave while transcribing.
struct VoiceBars: View {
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
