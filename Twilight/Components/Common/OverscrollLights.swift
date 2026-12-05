import Observation
import SwiftUI

// overscroll lights: pulling a scroll view past its top or bottom edge opens
// a drifting mesh of soft clouds in the logo colors behind the content, makes
// the accent buttons glow, and spreads the content a little like a stretched
// rope. everything follows the pull distance; idle scrolling inside the
// range changes nothing.

@Observable
final class OverscrollState {
    // points past the top and bottom edges
    var top: CGFloat = 0
    var bottom: CGFloat = 0
    // the scroll view's full frame and insets, for lights placed behind the
    // whole scroll view instead of inside its content
    var containerWidth: CGFloat = 0
    var containerHeight: CGFloat = 0
    var insetTop: CGFloat = 0
    var insetBottom: CGFloat = 0
}

enum OverscrollEdge {
    case top
    case bottom
}

// the logo colors: the crescent moon's sky blue, cyan and pale aqua, and the
// deep blue of the dark app icon fill
enum OverscrollPalette {
    static let colors: [Color] = [
        Color(hex: "#3AC8FF"),
        Color(hex: "#00D4E2"),
        Color(hex: "#85E8FD"),
        Color(hex: "#4C93FF"),
    ]
}

private struct OverscrollReading: Equatable {
    var distances: OverscrollDistances
    var containerWidth: CGFloat
    var containerHeight: CGFloat
    var insetTop: CGFloat
    var insetBottom: CGFloat
}

private struct OverscrollTracking: ViewModifier {
    let state: OverscrollState

    func body(content: Content) -> some View {
        Group {
            if #available(iOS 18.0, *) {
                content.onScrollGeometryChange(for: OverscrollReading.self) { geometry in
                    // the container size leaves out the content insets (the
                    // bars and safe areas the content scrolls under), so add
                    // them back for the scroll view's full frame
                    let insets = geometry.contentInsets
                    let height = geometry.containerSize.height + insets.top + insets.bottom
                    return OverscrollReading(
                        distances: OverscrollMath.distances(
                            offset: geometry.contentOffset.y,
                            contentHeight: geometry.contentSize.height,
                            containerHeight: height,
                            insetTop: insets.top,
                            insetBottom: insets.bottom
                        ),
                        containerWidth: geometry.containerSize.width + insets.leading + insets.trailing,
                        containerHeight: height,
                        insetTop: insets.top,
                        insetBottom: insets.bottom
                    )
                } action: { _, reading in
                    // write only what changed, so each reacting view updates
                    // only for the values it reads
                    if state.top != reading.distances.top { state.top = reading.distances.top }
                    if state.bottom != reading.distances.bottom { state.bottom = reading.distances.bottom }
                    if state.containerWidth != reading.containerWidth { state.containerWidth = reading.containerWidth }
                    if state.containerHeight != reading.containerHeight { state.containerHeight = reading.containerHeight }
                    if state.insetTop != reading.insetTop { state.insetTop = reading.insetTop }
                    if state.insetBottom != reading.insetBottom { state.insetBottom = reading.insetBottom }
                }
            } else {
                // scroll geometry needs ios 18; older systems keep the plain list
                content
            }
        }
        .environment(state)
    }
}

extension View {
    // tracks the pull past the edges of the scroll view inside this view and
    // shares it with the overscroll views inside
    func overscrollTracking(_ state: OverscrollState) -> some View {
        modifier(OverscrollTracking(state: state))
    }

    // spreads list items apart while the list is pulled
    func overscrollSpread(index: Int, count: Int) -> some View {
        modifier(OverscrollSpreadModifier(index: index, count: count))
    }

    // a pull from either edge makes an accent control glow and brighten
    func overscrollShine(color: Color, cornerRadius: CGFloat, strength: Double = 1) -> some View {
        modifier(OverscrollShineModifier(color: color, cornerRadius: cornerRadius, strength: strength))
    }
}

// a mesh gradient: a few very large, very soft clouds that overlap and blend
// into each other, with no edges or lines. x is the center as a fraction of
// the width, distance is points from the content edge, rx and ry are the half
// width and half height as fractions of the width, and tone picks a color.
private struct OverscrollCloud {
    let x: CGFloat
    let distance: CGFloat
    let rx: CGFloat
    let ry: CGFloat
    let tone: Int
}

private let overscrollClouds: [OverscrollCloud] = [
    OverscrollCloud(x: 0.05, distance: 40, rx: 0.75, ry: 0.85, tone: 0),
    OverscrollCloud(x: 0.7, distance: 20, rx: 0.65, ry: 0.7, tone: 2),
    OverscrollCloud(x: 1.0, distance: 200, rx: 0.8, ry: 0.95, tone: 1),
    OverscrollCloud(x: 0.25, distance: 340, rx: 0.85, ry: 0.9, tone: 3),
    OverscrollCloud(x: 0.6, distance: 520, rx: 0.9, ry: 1, tone: 0),
]

// the lights in the gap a pull opens. place it at a content edge, behind the
// content, with `.background(alignment: .top)` or `.background(alignment:
// .bottom)` on the scroll content; it hangs off a zero-height line there.
// the lights drift only while pulled, climb further out as the pull grows,
// and stand still under reduce motion.
struct OverscrollGlow: View {
    let edge: OverscrollEdge
    var maxOpacity: Double = 1

    @Environment(OverscrollState.self) private var overscroll: OverscrollState?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let overscroll {
            let distance = edge == .top ? overscroll.top : overscroll.bottom
            if distance > 0 {
                let width = overscroll.containerWidth
                let intensity = OverscrollMath.intensity(distance)
                TimelineView(.animation(paused: reduceMotion)) { context in
                    clouds(
                        time: reduceMotion ? 0 : OverscrollMath.loopTime(at: context.date),
                        intensity: reduceMotion ? 0 : intensity,
                        width: width
                    )
                }
                .frame(width: width, height: 0)
                .opacity(OverscrollMath.glowOpacity(intensity) * maxOpacity)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
    }

    private func clouds(time: Double, intensity: CGFloat, width: CGFloat) -> some View {
        ZStack {
            ForEach(overscrollClouds.indices, id: \.self) { index in
                let cloud = overscrollClouds[index]
                let color = OverscrollPalette.colors[cloud.tone % OverscrollPalette.colors.count]
                let rx = cloud.rx * width
                let ry = cloud.ry * width
                let motion = OverscrollMath.lightMotion(time: time, index: index)
                let away = OverscrollMath.cloudAway(
                    ry: ry,
                    distance: cloud.distance,
                    intensity: intensity,
                    drift: motion.dy
                )
                Rectangle()
                    .fill(
                        // a long, gentle falloff, so neighbors blend with no edge
                        EllipticalGradient(
                            stops: [
                                .init(color: color, location: 0),
                                .init(color: color.opacity(0.85), location: 0.4),
                                .init(color: color.opacity(0.35), location: 0.75),
                                .init(color: color.opacity(0), location: 1),
                            ],
                            center: .center,
                            startRadiusFraction: 0,
                            endRadiusFraction: 0.5
                        )
                    )
                    .frame(width: rx * 2, height: ry * 2)
                    .scaleEffect(motion.scale)
                    .opacity(motion.flicker)
                    .offset(
                        x: cloud.x * width - width / 2 + motion.dx * rx,
                        y: edge == .top ? -away : away
                    )
            }
        }
    }
}

// the lights for a scroll view whose content cannot hold a background, such
// as a List. use it as a background of the scroll view that ignores the safe
// area, so its frame matches the scroll view's own frame.
struct OverscrollContainerGlow: View {
    var maxOpacity: Double = 1

    @Environment(OverscrollState.self) private var overscroll: OverscrollState?

    var body: some View {
        if let overscroll {
            ZStack(alignment: .top) {
                Color.clear
                if overscroll.top > 0 {
                    OverscrollGlow(edge: .top, maxOpacity: maxOpacity)
                        .offset(y: overscroll.insetTop + overscroll.top)
                }
                if overscroll.bottom > 0 {
                    OverscrollGlow(edge: .bottom, maxOpacity: maxOpacity)
                        .offset(y: overscroll.containerHeight - overscroll.insetBottom - overscroll.bottom)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .allowsHitTesting(false)
        }
    }
}

// moves an item a little further than the content while the list is pulled,
// so the gaps between items open up. no movement under reduce motion.
private struct OverscrollSpreadModifier: ViewModifier {
    let index: Int
    let count: Int

    @Environment(OverscrollState.self) private var overscroll: OverscrollState?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.offset(y: offset)
    }

    private var offset: CGFloat {
        guard let overscroll, !reduceMotion else { return 0 }
        return OverscrollMath.spreadOffset(
            index: index,
            count: count,
            distances: OverscrollDistances(top: overscroll.top, bottom: overscroll.bottom)
        )
    }
}

// a halo in the control's color behind it and a white wash over it
private struct OverscrollShineModifier: ViewModifier {
    let color: Color
    let cornerRadius: CGFloat
    let strength: Double

    @Environment(OverscrollState.self) private var overscroll: OverscrollState?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let intensity = Double(OverscrollMath.intensity(max(overscroll?.top ?? 0, overscroll?.bottom ?? 0)))
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background {
                if intensity > 0 {
                    shape
                        .fill(color)
                        .shadow(color: color, radius: 14)
                        .scaleEffect(reduceMotion ? 1 : 1 + 0.08 * intensity * strength)
                        .opacity(min(1, intensity * strength * 1.2))
                        .allowsHitTesting(false)
                }
            }
            .overlay {
                if intensity > 0 {
                    shape
                        .fill(.white)
                        .opacity(intensity * strength * 0.3)
                        .allowsHitTesting(false)
                }
            }
    }
}
