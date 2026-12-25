import AtomicUI
import Foundation

/// A mark a chart draws by itself.
@MainActor @preconcurrency protocol MarkContent: PrimitiveChartContent {
    var mark: Mark { get }
}

extension MarkContent {
    public static func _collect(_ content: Self, into marks: inout _ChartMarks) { marks.items.append(content.mark) }
}

/// A bar (`Charts.BarMark`).
public struct BarMark: MarkContent {
    var mark: Mark

    private init(_ x: Place, _ y: Place, width: MarkDimension = .automatic, height: MarkDimension = .automatic, _ stacking: MarkStackingMethod = .unstacked) {
        mark = Mark(kind: .bar, x: x, y: y, width: width, height: height, stacking: stacking)
    }

    public init<X: Plottable, Y: Plottable>(
        x: PlottableValue<X>, y: PlottableValue<Y>, width: MarkDimension = .automatic, height: MarkDimension = .automatic,
        stacking: MarkStackingMethod = .standard
    ) { self.init(.at(x.datum), .at(y.datum), width: width, height: height, stacking) }

    public init<X: Plottable>(
        x: PlottableValue<X>, yStart: CGFloat? = nil, yEnd: CGFloat? = nil, width: MarkDimension = .automatic, stacking: MarkStackingMethod = .standard
    ) { self.init(.at(x.datum), .points(yStart, yEnd), width: width) }

    public init<Y: Plottable>(
        xStart: CGFloat? = nil, xEnd: CGFloat? = nil, y: PlottableValue<Y>, height: MarkDimension = .automatic, stacking: MarkStackingMethod = .standard
    ) { self.init(.points(xStart, xEnd), .at(y.datum), height: height) }

    public init<X: Plottable, Y: Plottable>(
        xStart: PlottableValue<X>, xEnd: PlottableValue<X>, y: PlottableValue<Y>, height: MarkDimension = .automatic
    ) { self.init(.between(xStart.datum, xEnd.datum), .at(y.datum), height: height) }

    public init<X: Plottable>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, yStart: CGFloat? = nil, yEnd: CGFloat? = nil) {
        self.init(.between(xStart.datum, xEnd.datum), .points(yStart, yEnd))
    }

    public init<X: Plottable, Y: Plottable>(
        x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>, width: MarkDimension = .automatic
    ) { self.init(.at(x.datum), .between(yStart.datum, yEnd.datum), width: width) }

    public init<Y: Plottable>(xStart: CGFloat? = nil, xEnd: CGFloat? = nil, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>) {
        self.init(.points(xStart, xEnd), .between(yStart.datum, yEnd.datum))
    }
}

/// A point of a line (`Charts.LineMark`).
public struct LineMark: MarkContent {
    var mark: Mark

    public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>) {
        mark = Mark(kind: .line, x: .at(x.datum), y: .at(y.datum))
    }

    public init<X: Plottable, Y: Plottable, S: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>, series: PlottableValue<S>) {
        self.init(x: x, y: y)
        mark.series = series.datum.value
    }
}

/// A point of the edge of an area (`Charts.AreaMark`).
public struct AreaMark: MarkContent {
    var mark: Mark

    public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>, stacking: MarkStackingMethod = .standard) {
        mark = Mark(kind: .area, x: .at(x.datum), y: .at(y.datum), stacking: stacking)
    }

    public init<X: Plottable, Y: Plottable>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, y: PlottableValue<Y>) {
        mark = Mark(kind: .area, x: .between(xStart.datum, xEnd.datum), y: .at(y.datum))
    }

    public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>) {
        mark = Mark(kind: .area, x: .at(x.datum), y: .between(yStart.datum, yEnd.datum))
    }

    public init<X: Plottable, Y: Plottable, S: Plottable>(
        x: PlottableValue<X>, y: PlottableValue<Y>, series: PlottableValue<S>, stacking: MarkStackingMethod = .standard
    ) {
        self.init(x: x, y: y, stacking: stacking)
        mark.series = series.datum.value
    }

    public init<X: Plottable, Y: Plottable, S: Plottable>(
        xStart: PlottableValue<X>, xEnd: PlottableValue<X>, y: PlottableValue<Y>, series: PlottableValue<S>
    ) {
        self.init(xStart: xStart, xEnd: xEnd, y: y)
        mark.series = series.datum.value
    }

    public init<X: Plottable, Y: Plottable, S: Plottable>(
        x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>, series: PlottableValue<S>
    ) {
        self.init(x: x, yStart: yStart, yEnd: yEnd)
        mark.series = series.datum.value
    }
}

/// A symbol at a point (`Charts.PointMark`).
public struct PointMark: MarkContent {
    var mark: Mark

    public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>) {
        mark = Mark(kind: .point, x: .at(x.datum), y: .at(y.datum))
    }
    public init<X: Plottable>(x: PlottableValue<X>, y: CGFloat? = nil) { mark = Mark(kind: .point, x: .at(x.datum), y: .points(y, y)) }
    public init<Y: Plottable>(x: CGFloat? = nil, y: PlottableValue<Y>) { mark = Mark(kind: .point, x: .points(x, x), y: .at(y.datum)) }
}

/// A rectangle (`Charts.RectangleMark`).
public struct RectangleMark: MarkContent {
    var mark: Mark

    private init(_ x: Place, _ y: Place, width: MarkDimension = .automatic, height: MarkDimension = .automatic) {
        mark = Mark(kind: .rectangle, x: x, y: y, width: width, height: height)
    }

    public init<X: Plottable, Y: Plottable>(
        x: PlottableValue<X>, y: PlottableValue<Y>, width: MarkDimension = .automatic, height: MarkDimension = .automatic
    ) { self.init(.at(x.datum), .at(y.datum), width: width, height: height) }

    public init<X: Plottable>(x: PlottableValue<X>, yStart: CGFloat? = nil, yEnd: CGFloat? = nil, width: MarkDimension = .automatic) {
        self.init(.at(x.datum), .points(yStart, yEnd), width: width)
    }

    public init<Y: Plottable>(xStart: CGFloat? = nil, xEnd: CGFloat? = nil, y: PlottableValue<Y>, height: MarkDimension = .automatic) {
        self.init(.points(xStart, xEnd), .at(y.datum), height: height)
    }

    public init<X: Plottable, Y: Plottable>(
        xStart: PlottableValue<X>, xEnd: PlottableValue<X>, y: PlottableValue<Y>, height: MarkDimension = .automatic
    ) { self.init(.between(xStart.datum, xEnd.datum), .at(y.datum), height: height) }

    public init<X: Plottable>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, yStart: CGFloat? = nil, yEnd: CGFloat? = nil) {
        self.init(.between(xStart.datum, xEnd.datum), .points(yStart, yEnd))
    }

    public init<X: Plottable, Y: Plottable>(
        x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>, width: MarkDimension = .automatic
    ) { self.init(.at(x.datum), .between(yStart.datum, yEnd.datum), width: width) }

    public init<Y: Plottable>(xStart: CGFloat? = nil, xEnd: CGFloat? = nil, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>) {
        self.init(.points(xStart, xEnd), .between(yStart.datum, yEnd.datum))
    }

    public init<X: Plottable, Y: Plottable>(
        xStart: PlottableValue<X>, xEnd: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>
    ) { self.init(.between(xStart.datum, xEnd.datum), .between(yStart.datum, yEnd.datum)) }

    public init(xStart: CGFloat? = nil, xEnd: CGFloat? = nil, yStart: CGFloat? = nil, yEnd: CGFloat? = nil) {
        self.init(.points(xStart, xEnd), .points(yStart, yEnd))
    }
}

/// A line across the plot, or a part of it (`Charts.RuleMark`).
public struct RuleMark: MarkContent {
    var mark: Mark

    private init(_ x: Place, _ y: Place) { mark = Mark(kind: .rule, x: x, y: y) }

    public init<Y: Plottable>(xStart: CGFloat? = nil, xEnd: CGFloat? = nil, y: PlottableValue<Y>) { self.init(.points(xStart, xEnd), .at(y.datum)) }
    public init<X: Plottable, Y: Plottable>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, y: PlottableValue<Y>) {
        self.init(.between(xStart.datum, xEnd.datum), .at(y.datum))
    }
    public init<X: Plottable>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, y: CGFloat? = nil) {
        self.init(.between(xStart.datum, xEnd.datum), .points(y, y))
    }
    public init<X: Plottable>(x: PlottableValue<X>, yStart: CGFloat? = nil, yEnd: CGFloat? = nil) { self.init(.at(x.datum), .points(yStart, yEnd)) }
    public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>) {
        self.init(.at(x.datum), .between(yStart.datum, yEnd.datum))
    }
    public init<Y: Plottable>(x: CGFloat? = nil, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>) {
        self.init(.points(x, x), .between(yStart.datum, yEnd.datum))
    }
}

/// A slice of a pie (`Charts.SectorMark`).
public struct SectorMark: MarkContent {
    var mark: Mark

    public init(
        angle: PlottableValue<some Plottable>, innerRadius: MarkDimension = .automatic, outerRadius: MarkDimension = .automatic, angularInset: CGFloat? = nil
    ) {
        mark = Mark(kind: .sector, x: .at(angle.datum), stacking: .standard)
        (mark.innerRadius, mark.outerRadius, mark.angularInset) = (innerRadius, outerRadius, angularInset ?? 0)
    }
}

// MARK: Functions

/// The points of a function; which ones is for the chart to say, once it knows its domain.
struct FunctionPlot {
    let domain: ClosedRange<Double>?
    let function: @Sendable (Double) -> (Double, Double)

    @MainActor func collect(_ kind: Mark.Kind, isRange: Bool, into marks: inout _ChartMarks) {
        let domain = domain ?? marks.items.numbers(along: \.x) ?? 0...1, count = 200
        let number = marks.items.count
        for index in 0...count {
            let x = domain.lowerBound + (domain.upperBound - domain.lowerBound) * Double(index) / Double(count)
            let (low, high) = function(x)
            guard low.isFinite, high.isFinite else { continue }
            func datum(_ value: Double) -> Datum { Datum(value: .number(value)) }
            var mark = Mark(kind: kind, x: .at(datum(x)), y: isRange ? .between(datum(low), datum(high)) : .at(datum(high)))
            mark.function = number
            marks.items.append(mark)
        }
    }
}

extension [Mark] {
    /// From the least to the greatest number along an axis.
    fileprivate func numbers(along axis: KeyPath<Mark, Place>) -> ClosedRange<Double>? {
        let numbers = flatMap { $0[keyPath: axis].data }.compactMap { if case .number(let number) = $0.value { number } else { nil } }
        guard let low = numbers.min(), let high = numbers.max(), low < high else { return nil }
        return low...high
    }
}

public struct FunctionLinePlotContent: PrimitiveChartContent {
    let plot: FunctionPlot
    public static func _collect(_ content: Self, into marks: inout _ChartMarks) { content.plot.collect(.line, isRange: false, into: &marks) }
}

public struct FunctionAreaPlotContent: PrimitiveChartContent {
    let plot: FunctionPlot
    public static func _collect(_ content: Self, into marks: inout _ChartMarks) { content.plot.collect(.area, isRange: true, into: &marks) }
}

/// The line of a function (`Charts.LinePlot`).
public struct LinePlot<Content> {
    let content: Content
}

extension LinePlot: ChartContent where Content: ChartContent {
    public var body: some ChartContent { content }
}

extension LinePlot where Content == FunctionLinePlotContent {
    public init(x: Text, y: Text, domain: ClosedRange<Double>? = nil, function: @escaping @Sendable (Double) -> Double) {
        content = FunctionLinePlotContent(plot: FunctionPlot(domain: domain) { (0, function($0)) })
    }
    public init(x: LocalizedStringKey, y: LocalizedStringKey, domain: ClosedRange<Double>? = nil, function: @escaping @Sendable (Double) -> Double) {
        self.init(x: Text(x), y: Text(y), domain: domain, function: function)
    }
    @_disfavoredOverload
    public init<S1: StringProtocol, S2: StringProtocol>(x: S1, y: S2, domain: ClosedRange<Double>? = nil, function: @escaping @Sendable (Double) -> Double) {
        self.init(x: Text(x), y: Text(y), domain: domain, function: function)
    }
}

/// The area under a function, or between two (`Charts.AreaPlot`).
public struct AreaPlot<Content> {
    let content: Content
}

extension AreaPlot: ChartContent where Content: ChartContent {
    public var body: some ChartContent { content }
}

extension AreaPlot where Content == FunctionAreaPlotContent {
    public init(x: Text, yStart: Text, yEnd: Text, domain: ClosedRange<Double>? = nil,
                function: @escaping @Sendable (Double) -> (yStart: Double, yEnd: Double)) {
        content = FunctionAreaPlotContent(plot: FunctionPlot(domain: domain) { let ends = function($0); return (ends.yStart, ends.yEnd) })
    }
    public init(x: LocalizedStringKey, yStart: LocalizedStringKey, yEnd: LocalizedStringKey, domain: ClosedRange<Double>? = nil,
                function: @escaping @Sendable (Double) -> (yStart: Double, yEnd: Double)) {
        self.init(x: Text(x), yStart: Text(yStart), yEnd: Text(yEnd), domain: domain, function: function)
    }
    public init(x: Text, y: Text, domain: ClosedRange<Double>? = nil, function: @escaping @Sendable (Double) -> Double) {
        content = FunctionAreaPlotContent(plot: FunctionPlot(domain: domain) { (0, function($0)) })
    }
    public init(x: LocalizedStringKey, y: LocalizedStringKey, domain: ClosedRange<Double>? = nil, function: @escaping @Sendable (Double) -> Double) {
        self.init(x: Text(x), y: Text(y), domain: domain, function: function)
    }
}
