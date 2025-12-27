import SwiftUI

// MARK: - Glowing Moon View
/// A moon icon with an animated breathing glow effect.
/// The glow pulses on a 4-second cycle to induce calm (typical relaxed breathing rhythm).
struct GlowingMoonView: View {
    let accentColor: Color
    let size: CGFloat

    @State private var isGlowing = false

    init(accentColor: Color = Color(hex: "#ffd700"), size: CGFloat = 80) {
        self.accentColor = accentColor
        self.size = size
    }

    var body: some View {
        ZStack {
            // Outer glow layers (behind the icon)
            glowLayer(radius: 40, opacity: 0.15)
            glowLayer(radius: 25, opacity: 0.25)
            glowLayer(radius: 12, opacity: 0.4)

            // Main moon icon
            Image(systemName: "moon.stars.fill")
                .font(.system(size: size))
                .foregroundColor(accentColor)
                .scaleEffect(isGlowing ? 1.05 : 1.0)
        }
        .onAppear {
            startBreathingAnimation()
        }
    }

    private func glowLayer(radius: CGFloat, opacity: Double) -> some View {
        Image(systemName: "moon.stars.fill")
            .font(.system(size: size))
            .foregroundColor(accentColor)
            .blur(radius: isGlowing ? radius * 1.5 : radius * 0.6)
            .opacity(isGlowing ? opacity * 1.6 : opacity * 0.5)
            .scaleEffect(isGlowing ? 1.15 : 1.0)
    }

    private func startBreathingAnimation() {
        withAnimation(
            .easeInOut(duration: 3.0)
            .repeatForever(autoreverses: true)
        ) {
            isGlowing = true
        }
    }
}

#Preview {
    ZStack {
        LinearGradient(
            colors: [Color(hex: "#0c1445"), Color(hex: "#2c1e5e")],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea()

        GlowingMoonView()
    }
}
