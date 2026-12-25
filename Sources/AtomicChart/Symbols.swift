import AtomicUI
import Foundation

/// A shape for the points of a chart (`Charts.ChartSymbolShape`).
public protocol ChartSymbolShape: Shape {
    /// Where the shape goes to look as large as the others, for a square of side one.
    var perceptualUnitRect: CGRect { get }
}

/// The unit rectangle with as much area in a circle as a square of side one.
private let evenRect = CGRect(x: 0.5 - 1 / Double.pi.squareRoot(), y: 0.5 - 1 / Double.pi.squareRoot(),
                              width: 2 / Double.pi.squareRoot(), height: 2 / Double.pi.squareRoot())

public struct AnyChartSymbolShape: ChartSymbolShape, @unchecked Sendable {
    let storage: any ChartSymbolShape
    public init(_ content: any ChartSymbolShape) { storage = content }
    public func path(in rect: CGRect) -> Path { storage.path(in: rect) }
    public var perceptualUnitRect: CGRect { storage.perceptualUnitRect }

    /// The symbol at a point, with an area or in a size.
    func path(at point: CGPoint, area: CGFloat, size: CGSize?) -> Path {
        let side = size ?? CGSize(width: area.squareRoot(), height: area.squareRoot()), unit = perceptualUnitRect
        return path(in: CGRect(x: point.x + (unit.minX - 0.5) * side.width, y: point.y + (unit.minY - 0.5) * side.height,
                               width: unit.width * side.width, height: unit.height * side.height))
    }
}

extension Circle: ChartSymbolShape {
    public var perceptualUnitRect: CGRect { evenRect }
}

/// The symbols there are (`Charts.BasicChartSymbolShape`).
public struct BasicChartSymbolShape: ChartSymbolShape, Equatable, Sendable {
    enum Kind: String { case circle, square, triangle, diamond, pentagon, plus, cross, asterisk }
    let kind: Kind

    /// The order they are given in: these for points, and others when there are lines too, whose symbols are hollow [O].
    static let forPoints: [BasicChartSymbolShape] = [.circle, .cross, .triangle, .plus, .square, .asterisk, .diamond]
    static let forLines: [BasicChartSymbolShape] = [.circle, .square, .triangle, .diamond, .pentagon]

    public var perceptualUnitRect: CGRect { evenRect }

    public func path(in rect: CGRect) -> Path {
        guard kind != .circle else { return Path(ellipseIn: rect) }
        return Path { path in
            func place(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: rect.minX + x / 100 * rect.width, y: rect.minY + y / 100 * rect.height) }
            for step in outline.steps {
                switch step {
                case .move(let x, let y): path.move(to: place(x, y))
                case .line(let x, let y): path.addLine(to: place(x, y))
                case .curve(let c): path.addCurve(to: place(c[4], c[5]), control1: place(c[0], c[1]), control2: place(c[2], c[3]))
                }
            }
            path.closeSubpath()
        }
    }

    private var outline: SymbolOutline { SymbolOutline.all[kind]! }
}

extension ChartSymbolShape where Self == BasicChartSymbolShape {
    public static var circle: BasicChartSymbolShape { .init(kind: .circle) }
    public static var square: BasicChartSymbolShape { .init(kind: .square) }
    public static var triangle: BasicChartSymbolShape { .init(kind: .triangle) }
    public static var diamond: BasicChartSymbolShape { .init(kind: .diamond) }
    public static var pentagon: BasicChartSymbolShape { .init(kind: .pentagon) }
    public static var plus: BasicChartSymbolShape { .init(kind: .plus) }
    public static var cross: BasicChartSymbolShape { .init(kind: .cross) }
    public static var asterisk: BasicChartSymbolShape { .init(kind: .asterisk) }
}

/// The outline of a symbol: a figure with straight sides and rounded corners, in a square of side 100.
struct SymbolOutline {
    enum Step { case move(Double, Double), line(Double, Double), curve([Double]) }
    var steps: [Step] = []

    /// The corners in order, turning at each one with `radius`; the ones that turn inwards are sharp.
    init(corners: [(Double, Double)], radius: Double) {
        let count = corners.count
        func toward(_ a: (Double, Double), _ b: (Double, Double), _ length: Double) -> (Double, Double) {
            let d = hypot(b.0 - a.0, b.1 - a.1)
            return (a.0 + (b.0 - a.0) / d * length, a.1 + (b.1 - a.1) / d * length)
        }
        for index in 0..<count {
            let before = corners[(index + count - 1) % count], corner = corners[index], after = corners[(index + 1) % count]
            let cross = (corner.0 - before.0) * (after.1 - corner.1) - (corner.1 - before.1) * (after.0 - corner.0)
            let u = (before.0 - corner.0, before.1 - corner.1), v = (after.0 - corner.0, after.1 - corner.1)
            let angle = acos((u.0 * v.0 + u.1 * v.1) / (hypot(u.0, u.1) * hypot(v.0, v.1)))
            guard cross > 0 else {
                steps.append(index == 0 ? .move(corner.0, corner.1) : .line(corner.0, corner.1))
                continue
            }
            let cut = radius / tan(angle / 2), turn = Double.pi - angle, handle = 4 / 3 * tan(turn / 4) * radius
            let start = toward(corner, before, cut), end = toward(corner, after, cut)
            let first = toward(start, corner, handle), second = toward(end, corner, handle)
            steps.append(index == 0 ? .move(start.0, start.1) : .line(start.0, start.1))
            steps.append(.curve([first.0, first.1, second.0, second.1, end.0, end.1]))
        }
    }

    static let all: [BasicChartSymbolShape.Kind: SymbolOutline] = {
        /// The corners of arms around the center, clockwise.
        func arms(_ count: Int, length: Double, half: Double, turned: Double = 0) -> [(Double, Double)] {
            let inner = half / tan(.pi / Double(count))
            return (0..<count).flatMap { index -> [(Double, Double)] in
                let angle = 2 * Double.pi * Double(index) / Double(count) - .pi / 2 + turned, c = cos(angle), s = sin(angle)
                func at(_ along: Double, _ across: Double) -> (Double, Double) { (50 + along * c - across * s, 50 + along * s + across * c) }
                return [at(length, -half), at(length, half), at(inner, half)]
            }
        }
        func regular(_ count: Int, radius: Double, turned: Double = 0, center: Double = 50) -> [(Double, Double)] {
            (0..<count).map { index in
                let angle = 2 * Double.pi * Double(index) / Double(count) - .pi / 2 + turned
                return (50 + radius * cos(angle), center + radius * sin(angle))
            }
        }
        return [
            .square: SymbolOutline(corners: [(4.26769, 4.26769), (95.7323, 4.26769), (95.7323, 95.7323), (4.26769, 95.7323)], radius: 12.4311),
            .triangle: SymbolOutline(corners: [(50, -11.3589), (113.664, 98.909), (-13.6638, 98.909)], radius: 12.4311),
            .diamond: SymbolOutline(corners: [(50, -10.1325), (110.1325, 50), (50, 110.1325), (-10.1325, 50)], radius: 12.4311),
            .pentagon: SymbolOutline(corners: regular(5, radius: 58.0, center: 54.8), radius: 12.4311),
            .plus: SymbolOutline(corners: arms(4, length: 56.90134, half: 18.7155), radius: 12.4311),
            .cross: SymbolOutline(corners: arms(4, length: 53.538, half: 18.7155, turned: .pi / 4), radius: 12.4311),
            .asterisk: SymbolOutline(corners: arms(6, length: 58.29978, half: 14.848), radius: 9.116),
        ]
    }()
}
