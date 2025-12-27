import SwiftUI

// MARK: - Onboarding Circular Time Picker
/// An enhanced circular time picker designed for the onboarding experience.
/// Features a glowing arc, smooth gestures, haptic feedback, and visual feedback on sleep duration.
struct OnboardingCircularTimePicker: View {
    @Binding var sleepTime: Date
    @Binding var wakeTime: Date
    var theme: AppTheme
    var size: CGFloat = 280

    // Internal angles (0-360 where 0 is 12 o'clock)
    @State private var sleepAngle: Double = 0
    @State private var wakeAngle: Double = 0

    // Gesture state
    @State private var isDraggingSleep = false
    @State private var isDraggingWake = false
    @State private var showPulse = false

    // Haptics
    private let impactLight = UIImpactFeedbackGenerator(style: .light)
    private let impactMedium = UIImpactFeedbackGenerator(style: .medium)

    var body: some View {
        GeometryReader { proxy in
            let center = CGPoint(x: proxy.size.width / 2, y: proxy.size.height / 2)

            ZStack {
                // 1. Outer glow ring (ambient)
                Circle()
                    .stroke(
                        AngularGradient(
                            gradient: Gradient(colors: [
                                Color.purple.opacity(0.1),
                                Color.indigo.opacity(0.2),
                                Color.purple.opacity(0.1)
                            ]),
                            center: .center
                        ),
                        lineWidth: 50
                    )
                    .frame(width: size + 20, height: size + 20)
                    .blur(radius: 15)
                    .opacity(0.6)

                // 2. Background track with subtle gradient
                Circle()
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.08),
                                Color.white.opacity(0.03)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 40
                    )
                    .frame(width: size, height: size)

                // 3. Active arc with glow effect
                activeArc
                    .frame(width: size, height: size)
                    .shadow(color: Color.purple.opacity(0.5), radius: 10, x: 0, y: 0)
                    .shadow(color: Color.orange.opacity(0.3), radius: 20, x: 0, y: 0)

                // 4. Hour markers
                hourMarkers

                // 5. Sleep knob (moon)
                knob(
                    icon: "moon.fill",
                    color: Color(hex: "#7B68EE"),
                    angle: sleepAngle,
                    isDragging: isDraggingSleep,
                    center: center
                )

                // 6. Wake knob (sun)
                knob(
                    icon: "sun.max.fill",
                    color: Color(hex: "#FFB347"),
                    angle: wakeAngle,
                    isDragging: isDraggingWake,
                    center: center
                )

                // 7. Center content
                centerContent
            }
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        handleDrag(value: value, center: center)
                    }
                    .onEnded { _ in
                        isDraggingSleep = false
                        isDraggingWake = false
                        impactMedium.impactOccurred()
                    }
            )
            .onAppear {
                setAnglesFromDates()
                // Start pulse animation
                withAnimation(.easeInOut(duration: 2).repeatForever(autoreverses: true)) {
                    showPulse = true
                }
            }
            .onChange(of: sleepTime) { _, _ in setAnglesFromDates() }
            .onChange(of: wakeTime) { _, _ in setAnglesFromDates() }
        }
        .frame(width: size + 80, height: size + 80)
    }

    // MARK: - Active Arc

    @ViewBuilder
    private var activeArc: some View {
        let startFrac = sleepAngle / 360
        let rawEndFrac = wakeAngle / 360
        let endFrac = rawEndFrac < startFrac ? rawEndFrac + 1.0 : rawEndFrac

        if endFrac > 1.0 {
            ZStack {
                Circle()
                    .trim(from: startFrac, to: 1.0)
                    .stroke(arcGradient, style: StrokeStyle(lineWidth: 40, lineCap: .round))
                    .rotationEffect(.degrees(-90))

                Circle()
                    .trim(from: 0.0, to: endFrac - 1.0)
                    .stroke(arcGradient, style: StrokeStyle(lineWidth: 40, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        } else {
            Circle()
                .trim(from: startFrac, to: endFrac)
                .stroke(arcGradient, style: StrokeStyle(lineWidth: 40, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }

    private var arcGradient: AngularGradient {
        AngularGradient(
            gradient: Gradient(colors: [
                Color(hex: "#667eea"),  // Soft indigo
                Color(hex: "#764ba2"),  // Purple
                Color(hex: "#f093fb"),  // Pink
                Color(hex: "#f5576c"),  // Coral
                Color(hex: "#FFB347")   // Orange (wake)
            ]),
            center: .center,
            startAngle: .degrees(sleepAngle - 90),
            endAngle: .degrees(wakeAngle - 90 + (wakeAngle < sleepAngle ? 360 : 0))
        )
    }

    // MARK: - Hour Markers

    private var hourMarkers: some View {
        ZStack {
            // Main hour numbers (12, 6, 18, 24)
            ForEach([0, 6, 12, 18], id: \.self) { hour in
                let angle = Double(hour) / 24 * 360
                let isMainHour = hour == 0 || hour == 12

                VStack(spacing: 4) {
                    Text(hour == 0 ? "12" : "\(hour)")
                        .font(.system(size: isMainHour ? 14 : 12, weight: .semibold, design: .rounded))
                        .foregroundColor(theme.textSecondary.opacity(isMainHour ? 1 : 0.7))

                    Text(hour < 12 ? "AM" : "PM")
                        .font(.system(size: 8, weight: .medium))
                        .foregroundColor(theme.textSecondary.opacity(0.5))
                }
                .offset(y: -(size / 2 + 35))
                .rotationEffect(.degrees(angle))
            }

            // Small tick marks
            ForEach(0..<24, id: \.self) { i in
                if i % 6 != 0 {
                    Capsule()
                        .fill(Color.white.opacity(0.15))
                        .frame(width: 2, height: i % 3 == 0 ? 8 : 4)
                        .offset(y: -(size / 2 + 8))
                        .rotationEffect(.degrees(Double(i) / 24 * 360))
                }
            }
        }
    }

    // MARK: - Knob

    private func knob(icon: String, color: Color, angle: Double, isDragging: Bool, center: CGPoint) -> some View {
        let radius = size / 2
        let x = center.x + radius * sin(CGFloat.pi * 2 * angle / 360)
        let y = center.y - radius * cos(CGFloat.pi * 2 * angle / 360)

        return ZStack {
            // Outer glow when dragging
            if isDragging {
                Circle()
                    .fill(color.opacity(0.3))
                    .frame(width: 64, height: 64)
                    .blur(radius: 8)
            }

            // Knob background
            Circle()
                .fill(
                    LinearGradient(
                        colors: [Color.white, Color.white.opacity(0.9)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 52, height: 52)
                .shadow(color: color.opacity(0.4), radius: isDragging ? 12 : 6, x: 0, y: 2)
                .shadow(color: .black.opacity(0.2), radius: 4, x: 0, y: 2)

            // Icon
            Image(systemName: icon)
                .font(.system(size: 22, weight: .semibold))
                .foregroundColor(color)
        }
        .scaleEffect(isDragging ? 1.15 : 1.0)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isDragging)
        .position(x: x, y: y)
    }

    // MARK: - Center Content

    private var centerContent: some View {
        let (hours, minutes) = sleepDuration
        let isHealthy = hours >= 7 && hours <= 9

        return VStack(spacing: 6) {
            // Duration
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text("\(hours)")
                    .font(.system(size: 48, weight: .bold, design: .rounded))
                Text("h")
                    .font(.system(size: 24, weight: .medium, design: .rounded))
                    .foregroundColor(theme.textSecondary)
                Text("\(minutes)")
                    .font(.system(size: 48, weight: .bold, design: .rounded))
                Text("m")
                    .font(.system(size: 24, weight: .medium, design: .rounded))
                    .foregroundColor(theme.textSecondary)
            }
            .foregroundColor(isHealthy ? theme.success : theme.textPrimary)
            .animation(.easeInOut(duration: 0.2), value: hours)
            .animation(.easeInOut(duration: 0.2), value: minutes)

            // Label
            Text("sleep duration")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(theme.textSecondary)

            // Status indicator
            HStack(spacing: 4) {
                Image(systemName: isHealthy ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .font(.system(size: 12))
                Text(sleepQualityMessage(hours: hours))
                    .font(.system(size: 11, weight: .medium))
            }
            .foregroundColor(isHealthy ? theme.success : theme.warning)
            .padding(.top, 4)
        }
    }

    // MARK: - Helpers

    private var sleepDuration: (hours: Int, minutes: Int) {
        var diff = wakeAngle - sleepAngle
        if diff < 0 { diff += 360 }
        let totalMinutes = Int((diff / 360) * 24 * 60)
        return (totalMinutes / 60, totalMinutes % 60)
    }

    private func sleepQualityMessage(hours: Int) -> String {
        switch hours {
        case 0..<6: return "Add more sleep"
        case 6..<7: return "Almost ideal"
        case 7...9: return "Perfect amount!"
        default: return "Extra rest time"
        }
    }

    private func dateToAngle(_ date: Date) -> Double {
        let cal = Calendar.current
        let comps = cal.dateComponents([.hour, .minute], from: date)
        let totalMins = Double(comps.hour ?? 0) * 60 + Double(comps.minute ?? 0)
        return (totalMins / (24 * 60)) * 360
    }

    private func setAnglesFromDates() {
        if !isDraggingSleep { sleepAngle = dateToAngle(sleepTime) }
        if !isDraggingWake { wakeAngle = dateToAngle(wakeTime) }
    }

    private func handleDrag(value: DragGesture.Value, center: CGPoint) {
        let vector = CGVector(dx: value.location.x - center.x, dy: value.location.y - center.y)
        let angleRad = atan2(vector.dy, vector.dx)
        var angleDeg = angleRad * 180 / .pi + 90
        if angleDeg < 0 { angleDeg += 360 }

        // Determine which knob to grab
        if !isDraggingSleep && !isDraggingWake {
            let sleepDist = abs(angleDifference(angle1: angleDeg, angle2: sleepAngle))
            let wakeDist = abs(angleDifference(angle1: angleDeg, angle2: wakeAngle))
            let threshold: Double = 35

            if sleepDist < threshold && sleepDist < wakeDist {
                isDraggingSleep = true
                impactLight.impactOccurred()
            } else if wakeDist < threshold {
                isDraggingWake = true
                impactLight.impactOccurred()
            } else {
                return
            }
        }

        // Snap to 5-minute intervals (1.25 degrees)
        let snapDeg = 1.25
        let snappedAngle = round(angleDeg / snapDeg) * snapDeg

        if isDraggingSleep && snappedAngle != sleepAngle {
            sleepAngle = snappedAngle
            updateTime(isSleep: true, angle: snappedAngle)
            impactLight.impactOccurred()
        } else if isDraggingWake && snappedAngle != wakeAngle {
            wakeAngle = snappedAngle
            updateTime(isSleep: false, angle: snappedAngle)
            impactLight.impactOccurred()
        }
    }

    private func angleDifference(angle1: Double, angle2: Double) -> Double {
        var diff = angle1 - angle2
        if diff > 180 { diff -= 360 }
        if diff < -180 { diff += 360 }
        return diff
    }

    private func updateTime(isSleep: Bool, angle: Double) {
        let totalMinutes = (angle / 360) * (24 * 60)
        let hours = Int(totalMinutes) / 60
        let minutes = Int(totalMinutes) % 60

        let cal = Calendar.current
        let baseDate = isSleep ? sleepTime : wakeTime
        var comps = cal.dateComponents([.year, .month, .day], from: baseDate)
        comps.hour = hours
        comps.minute = minutes

        if let newDate = cal.date(from: comps) {
            if isSleep {
                sleepTime = newDate
            } else {
                wakeTime = newDate
            }
        }
    }
}

// MARK: - Preview
#Preview {
    @Previewable @State var sleepTime = Calendar.current.date(
        from: DateComponents(hour: 22, minute: 30)
    )!
    @Previewable @State var wakeTime = Calendar.current.date(
        from: DateComponents(hour: 7, minute: 0)
    )!

    ZStack {
        LinearGradient(
            colors: [Color(hex: "#0c1445"), Color(hex: "#2c1e5e")],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea()

        OnboardingCircularTimePicker(
            sleepTime: $sleepTime,
            wakeTime: $wakeTime,
            theme: ThemeManager.shared.currentTheme(for: .dark)
        )
    }
}
