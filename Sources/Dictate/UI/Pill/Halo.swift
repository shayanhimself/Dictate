import SwiftUI

/// Light that blooms around the pill once, at both ends, and flows along its edge as it fades.
struct Halo: View {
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
            return Gradient.Stop(color: Color(nsColor: PillColors.accent).opacity(brightness), location: angle / 360)
        })
}
