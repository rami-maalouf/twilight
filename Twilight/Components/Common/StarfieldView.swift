import SwiftUI

// MARK: - Star Model
struct Star: Identifiable {
    let id = UUID()
    let x: CGFloat
    let y: CGFloat
    let size: CGFloat
    let initialOpacity: Double
    let twinkleDuration: Double
    let delay: Double
}

// MARK: - Shooting Star Model
struct ShootingStar: Identifiable {
    let id = UUID()
    let startX: CGFloat
    let startY: CGFloat
    let angle: Double // radians
    let length: CGFloat
}

// MARK: - Starfield Background View
struct StarfieldView: View {
    let starCount: Int
    let showShootingStars: Bool

    @State private var stars: [Star] = []
    @State private var shootingStar: ShootingStar?
    @State private var shootingStarProgress: CGFloat = 0
    @State private var shootingStarOpacity: Double = 0

    init(starCount: Int = 40, showShootingStars: Bool = true) {
        self.starCount = starCount
        self.showShootingStars = showShootingStars
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // Twinkling stars layer
                ForEach(stars) { star in
                    TwinklingStar(star: star)
                }

                // Shooting star layer
                if let shootingStar = shootingStar {
                    ShootingStarView(
                        star: shootingStar,
                        progress: shootingStarProgress,
                        opacity: shootingStarOpacity
                    )
                }
            }
            .onAppear {
                generateStars(in: geometry.size)
                if showShootingStars {
                    scheduleShootingStar(in: geometry.size)
                }
            }
        }
    }

    private func generateStars(in size: CGSize) {
        stars = (0..<starCount).map { _ in
            Star(
                x: CGFloat.random(in: 0...size.width),
                y: CGFloat.random(in: 0...size.height),
                size: CGFloat.random(in: 1.5...3.5),
                initialOpacity: Double.random(in: 0.3...0.8),
                twinkleDuration: Double.random(in: 1.5...4.0),
                delay: Double.random(in: 0...3.0)
            )
        }
    }

    private func scheduleShootingStar(in size: CGSize) {
        // Schedule first shooting star after 3-6 seconds
        let initialDelay = Double.random(in: 3...6)
        DispatchQueue.main.asyncAfter(deadline: .now() + initialDelay) {
            triggerShootingStar(in: size)
        }
    }

    private func triggerShootingStar(in size: CGSize) {
        // Create shooting star from top area, moving diagonally down
        let star = ShootingStar(
            startX: CGFloat.random(in: size.width * 0.2...size.width * 0.8),
            startY: CGFloat.random(in: 0...size.height * 0.3),
            angle: Double.random(in: 0.3...0.8), // ~17° to ~46° from horizontal
            length: CGFloat.random(in: 80...150)
        )

        shootingStar = star
        shootingStarProgress = 0
        shootingStarOpacity = 0

        // Animate shooting star
        withAnimation(.easeIn(duration: 0.15)) {
            shootingStarOpacity = 1.0
        }

        withAnimation(.easeOut(duration: 1.2)) {
            shootingStarProgress = 1.0
        }

        // Fade out and cleanup
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            withAnimation(.easeOut(duration: 0.4)) {
                shootingStarOpacity = 0
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            shootingStar = nil
            // Schedule next shooting star
            let nextDelay = Double.random(in: 5...10)
            DispatchQueue.main.asyncAfter(deadline: .now() + nextDelay) {
                triggerShootingStar(in: size)
            }
        }
    }
}

// MARK: - Individual Twinkling Star
struct TwinklingStar: View {
    let star: Star
    @State private var opacity: Double = 0.3

    var body: some View {
        Circle()
            .fill(Color.white)
            .frame(width: star.size, height: star.size)
            .opacity(opacity)
            .blur(radius: star.size > 2.5 ? 0.5 : 0)
            .position(x: star.x, y: star.y)
            .onAppear {
                // Delay start of animation for each star
                DispatchQueue.main.asyncAfter(deadline: .now() + star.delay) {
                    withAnimation(
                        .easeInOut(duration: star.twinkleDuration)
                        .repeatForever(autoreverses: true)
                    ) {
                        opacity = star.initialOpacity
                    }
                }
            }
    }
}

// MARK: - Shooting Star View
struct ShootingStarView: View {
    let star: ShootingStar
    let progress: CGFloat
    let opacity: Double

    var body: some View {
        Canvas { context, size in
            let endX = star.startX + cos(star.angle) * star.length * progress
            let endY = star.startY + sin(star.angle) * star.length * progress

            // Calculate trail start (shorter than full path)
            let trailLength = min(star.length * 0.6, star.length * progress)
            let trailStartX = endX - cos(star.angle) * trailLength
            let trailStartY = endY - sin(star.angle) * trailLength

            var path = Path()
            path.move(to: CGPoint(x: trailStartX, y: trailStartY))
            path.addLine(to: CGPoint(x: endX, y: endY))

            // Create gradient for trail
            let gradient = Gradient(colors: [
                Color.white.opacity(0),
                Color.white.opacity(0.6),
                Color.white
            ])

            context.stroke(
                path,
                with: .linearGradient(
                    gradient,
                    startPoint: CGPoint(x: trailStartX, y: trailStartY),
                    endPoint: CGPoint(x: endX, y: endY)
                ),
                lineWidth: 2
            )

            // Bright head
            let headRect = CGRect(x: endX - 2, y: endY - 2, width: 4, height: 4)
            context.fill(Ellipse().path(in: headRect), with: .color(.white))
        }
        .opacity(opacity)
        .allowsHitTesting(false)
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

        StarfieldView()
    }
}
