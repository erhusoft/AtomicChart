import AtomicUI
import Foundation

/// How a line goes from a point to the next one (`Charts.InterpolationMethod`).
public struct InterpolationMethod: Sendable, CustomStringConvertible {
    enum Storage { case linear, cardinal(tension: CGFloat), catmullRom(alpha: CGFloat), step(transition: CGFloat), monotone }
    let storage: Storage

    public static let linear = InterpolationMethod(storage: .linear)
    public static let cardinal = cardinal(tension: 0)
    public static func cardinal(tension: CGFloat) -> InterpolationMethod { InterpolationMethod(storage: .cardinal(tension: tension)) }
    public static let catmullRom = catmullRom(alpha: 0.5)
    public static func catmullRom(alpha: CGFloat) -> InterpolationMethod { InterpolationMethod(storage: .catmullRom(alpha: alpha)) }
    /// A curve that never goes past its points.
    public static let monotone = InterpolationMethod(storage: .monotone)
    public static let stepStart = InterpolationMethod(storage: .step(transition: 0))
    public static let stepCenter = InterpolationMethod(storage: .step(transition: 0.5))
    public static let stepEnd = InterpolationMethod(storage: .step(transition: 1))
    public var description: String { "\(storage)" }

    /// Goes on from the first of `points` through the others.
    func add(_ points: [CGPoint], to path: inout Path) {
        guard points.count > 1 else { return }
        guard points.count > 2 || isStep else { path.addLine(to: points[1]); return }
        let last = points.count - 1
        switch storage {
        case .linear: points.dropFirst().forEach { path.addLine(to: $0) }
        case .step(let transition):
            for (from, to) in zip(points, points.dropFirst()) {
                let x = from.x + (to.x - from.x) * transition
                path.addLine(to: CGPoint(x: x, y: from.y))
                path.addLine(to: CGPoint(x: x, y: to.y))
                path.addLine(to: to)
            }
        case .cardinal(let tension):
            let k = (1 - tension) / 6
            for index in 0..<last {
                let before = points[max(index - 1, 0)], from = points[index], to = points[index + 1], after = points[min(index + 2, last)]
                path.addCurve(to: to, control1: CGPoint(x: from.x + (to.x - before.x) * k, y: from.y + (to.y - before.y) * k),
                              control2: CGPoint(x: to.x - (after.x - from.x) * k, y: to.y - (after.y - from.y) * k))
            }
        case .catmullRom(let alpha):
            func length(_ a: CGPoint, _ b: CGPoint) -> Double { pow(hypot(b.x - a.x, b.y - a.y), Double(alpha)) }
            for index in 0..<last {
                let before = points[max(index - 1, 0)], from = points[index], to = points[index + 1], after = points[min(index + 2, last)]
                let d1 = length(before, from), d2 = length(from, to), d3 = length(to, after)
                var first = from, second = to
                if d1 > 1e-9 {
                    let a = 2 * d1 * d1 + 3 * d1 * d2 + d2 * d2, n = 3 * d1 * (d1 + d2)
                    first = CGPoint(x: (from.x * a - before.x * d2 * d2 + to.x * d1 * d1) / n, y: (from.y * a - before.y * d2 * d2 + to.y * d1 * d1) / n)
                }
                if d3 > 1e-9 {
                    let b = 2 * d3 * d3 + 3 * d3 * d2 + d2 * d2, m = 3 * d3 * (d3 + d2)
                    second = CGPoint(x: (to.x * b + from.x * d3 * d3 - after.x * d2 * d2) / m, y: (to.y * b + from.y * d3 * d3 - after.y * d2 * d2) / m)
                }
                path.addCurve(to: to, control1: first, control2: second)
            }
        case .monotone:
            let slopes = Self.slopes(points)
            for index in 0..<last {
                let from = points[index], to = points[index + 1], third = (to.x - from.x) / 3
                path.addCurve(to: to, control1: CGPoint(x: from.x + third, y: from.y + third * slopes[index]),
                              control2: CGPoint(x: to.x - third, y: to.y - third * slopes[index + 1]))
            }
        }
    }

    private var isStep: Bool { if case .step = storage { true } else { false } }

    /// The slope at each point so that no curve goes past them (Steffen, 1990).
    private static func slopes(_ points: [CGPoint]) -> [Double] {
        func rise(_ i: Int) -> Double {
            let run = points[i + 1].x - points[i].x
            return run == 0 ? 0 : (points[i + 1].y - points[i].y) / run
        }
        let last = points.count - 1
        var slopes = [Double](repeating: 0, count: points.count)
        for i in 1..<last {
            let h0 = points[i].x - points[i - 1].x, h1 = points[i + 1].x - points[i].x, s0 = rise(i - 1), s1 = rise(i)
            guard h0 + h1 != 0, s0 * s1 > 0 else { continue }
            let p = (s0 * h1 + s1 * h0) / (h0 + h1)
            slopes[i] = (s0 < 0 ? -2 : 2) * min(abs(s0), abs(s1), abs(p) / 2)
        }
        slopes[0] = (3 * rise(0) - slopes[1]) / 2
        slopes[last] = (3 * rise(last - 1) - slopes[last - 1]) / 2
        return slopes
    }
}
