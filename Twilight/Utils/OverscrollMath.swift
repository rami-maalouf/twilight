import CoreGraphics
import Foundation

// pure overscroll math shared by the scroll tracking and the views that
// react to a pull past the top or bottom edge of a scroll view.

struct OverscrollDistances: Equatable {
    // points the content is pulled past each edge; zero inside the range
    var top: CGFloat = 0
    var bottom: CGFloat = 0
}

struct OverscrollLightMotion: Equatable {
    // fractions of the light's half width and half height it drifts from
    // its home position
    var dx: Double
    var dy: Double
    // size of the light
    var scale: Double
    // 0...1 brightness of the light
    var flicker: Double
}

enum OverscrollMath {
    // the pull distance at which an effect reaches half of its strength
    static let halfDistance: CGFloat = 160

    // one full loop of the drifting lights
    static let loopDuration: TimeInterval = 12

    // points the content is pulled past each edge. the offset and insets are
    // the scroll view's own values (at rest the offset is -insetTop), and
    // the container height is the scroll view's full frame, insets included.
    static func distances(
        offset: CGFloat,
        contentHeight: CGFloat,
        containerHeight: CGFloat,
        insetTop: CGFloat,
        insetBottom: CGFloat
    ) -> OverscrollDistances {
        let minOffset = -insetTop
        let maxOffset = max(minOffset, contentHeight + insetBottom - containerHeight)
        return OverscrollDistances(
            top: max(0, minOffset - offset),
            bottom: max(0, offset - maxOffset)
        )
    }

    // eases a pull into 0..<1: small pulls stay subtle, larger pulls keep
    // adding light, and a long "rope climb" approaches but never passes full
    // strength
    static func intensity(_ distance: CGFloat, halfDistance: CGFloat = halfDistance) -> CGFloat {
        // also rejects nan
        guard distance > 0 else { return 0 }
        return distance / (distance + halfDistance)
    }

    // faint at a small pull, full well before the pull ends
    static func glowOpacity(_ intensity: CGFloat) -> CGFloat {
        min(1, 1.5 * max(0, intensity))
    }

    // extra offset for an item while the list is pulled past an edge, so the
    // items spread apart a little like a stretched rope. `fromEdge` counts
    // items away from the pulled edge; items further away move more.
    static func spread(
        intensity: CGFloat,
        fromEdge: Int,
        step: CGFloat = 10,
        maxSteps: Int = 6
    ) -> CGFloat {
        intensity * step * CGFloat(min(max(fromEdge, 0), maxSteps))
    }

    // the vertical offset of the item at `index` of `count` items: down for a
    // pull past the top, up for a pull past the bottom
    static func spreadOffset(index: Int, count: Int, distances: OverscrollDistances) -> CGFloat {
        let down = spread(intensity: intensity(distances.top), fromEdge: index)
        let up = spread(intensity: intensity(distances.bottom), fromEdge: count - 1 - index)
        return down - up
    }

    // how far a cloud's center sits from the content edge. a third of the
    // cloud's height is kept clear of the edge, so the light stays in the
    // opened gap, and the cloud climbs further out as the pull grows.
    static func cloudAway(ry: CGFloat, distance: CGFloat, intensity: CGFloat, drift: CGFloat = 0) -> CGFloat {
        ry / 3 + distance * (0.6 + 0.8 * intensity) + drift * ry
    }

    // the position in the drift loop at `date`, 0..<1
    static func loopTime(at date: Date) -> Double {
        let seconds = date.timeIntervalSinceReferenceDate
        let phase = seconds.truncatingRemainder(dividingBy: loopDuration)
        return (phase < 0 ? phase + loopDuration : phase) / loopDuration
    }

    // the drift of one light at `time` (one loop per unit). every wave has a
    // whole number of cycles per loop, so the loop has no visible seam, and
    // each light has its own phase, speed and direction, so the lights
    // wander past each other instead of moving in step.
    static func lightMotion(time: Double, index: Int) -> OverscrollLightMotion {
        let turn = time * 2 * Double.pi
        let phase = Double(index) * 1.7
        let direction: Double = index % 2 == 0 ? 1 : -1
        let slow = Double(1 + index % 2)
        let fast = Double(2 + index % 3)
        return OverscrollLightMotion(
            dx: 0.3 * sin(direction * slow * turn + phase),
            dy: 0.2 * sin(fast * turn + 2 * phase),
            scale: 1 + 0.2 * sin(slow * turn + 1.3 * phase),
            flicker: 0.75 + 0.25 * sin(direction * fast * turn + 0.7 * phase)
        )
    }
}
