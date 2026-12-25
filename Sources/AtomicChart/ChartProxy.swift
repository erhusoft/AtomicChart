import AtomicUI
import Foundation

/// Goes from the values of a chart to their places and back (`Charts.ChartProxy`).
public struct ChartProxy {
    let layout: ChartLayout

    /// The frame of the plot, for a geometry reader around the chart.
    public var plotFrame: Anchor<CGRect>? { Anchor(value: layout.plot) }
    public var plotContainerFrame: Anchor<CGRect>? { plotFrame }
    public var plotAreaFrame: Anchor<CGRect> { Anchor(value: layout.plot) }
    public var plotSize: CGSize { layout.plot.size }
    public var plotAreaSize: CGSize { plotSize }

    public func position<P: Plottable>(forX value: P) -> CGFloat? { layout.x.position(value.plotValue).map { CGFloat($0) } }
    public func position<P: Plottable>(forY value: P) -> CGFloat? { layout.y.position(value.plotValue).map { CGFloat($0) } }
    public func position<X: Plottable, Y: Plottable>(for point: (x: X, y: Y)) -> CGPoint? {
        guard let x = position(forX: point.x), let y = position(forY: point.y) else { return nil }
        return CGPoint(x: x, y: y)
    }

    private func range(_ value: PlotValue, _ scale: AxisScale) -> ClosedRange<CGFloat>? {
        if case .category(let name) = value { return scale.band(name).map { CGFloat($0.lowerBound)...CGFloat($0.upperBound) } }
        return scale.position(value).map { CGFloat($0)...CGFloat($0) }
    }
    public func positionRange<P: Plottable>(forX value: P) -> ClosedRange<CGFloat>? { range(value.plotValue, layout.x) }
    public func positionRange<P: Plottable>(forY value: P) -> ClosedRange<CGFloat>? { range(value.plotValue, layout.y) }
    public func positionRange<X: Plottable, Y: Plottable>(for point: (x: X, y: Y)) -> CGRect? {
        guard let x = positionRange(forX: point.x), let y = positionRange(forY: point.y) else { return nil }
        return CGRect(x: x.lowerBound, y: y.lowerBound, width: x.upperBound - x.lowerBound, height: y.upperBound - y.lowerBound)
    }

    public func value<P: Plottable>(atX position: CGFloat, as: P.Type = P.self) -> P? { layout.x.value(at: Double(position)).flatMap(P.from) }
    public func value<P: Plottable>(atY position: CGFloat, as: P.Type = P.self) -> P? { layout.y.value(at: Double(position)).flatMap(P.from) }
    public func value<X: Plottable, Y: Plottable>(at position: CGPoint, as: (X, Y).Type = (X, Y).self) -> (X, Y)? {
        guard let x: X = value(atX: position.x), let y: Y = value(atY: position.y) else { return nil }
        return (x, y)
    }

    public func foregroundStyle<P: Plottable>(for value: P) -> AnyShapeStyle? { layout.style(for: value.plotValue) }
    public func lineStyle<P: Plottable>(for value: P) -> StrokeStyle? { layout.lineStyle(for: value.plotValue) }
    public func symbol<P: Plottable>(for value: P) -> AnyChartSymbolShape? { layout.symbol(for: value.plotValue) }
    public func symbolSize<P: Plottable>(for value: P) -> CGFloat? { layout.sizeValues.isEmpty ? nil : layout.symbolArea(for: value.plotValue) }

    /// Dates are numbers too, for who asks for them.
    private static func amount<P: Plottable>(_ value: PlotValue) -> P? {
        P.from(value) ?? value.amount.flatMap { P.from(.number($0)) }
    }
    public func xDomain<P: Plottable>(dataType: P.Type) -> [P] { layout.x.domain.compactMap(Self.amount) }
    public func yDomain<P: Plottable>(dataType: P.Type) -> [P] { layout.y.domain.compactMap(Self.amount) }
    public func foregroundStyleDomain<P: Plottable>(dataType: P.Type) -> [P] { (layout.options.styles.domain ?? layout.styleValues).compactMap(P.from) }
    public func symbolDomain<P: Plottable>(dataType: P.Type) -> [P] { (layout.options.symbols.domain ?? layout.symbolValues).compactMap(P.from) }
    public func symbolSizeDomain<P: Plottable>(dataType: P.Type) -> [P] { (layout.options.sizes.domain ?? layout.sizeValues).compactMap(P.from) }
    public func lineStyleDomain<P: Plottable>(dataType: P.Type) -> [P] { (layout.options.lines.domain ?? layout.lineValues).compactMap(P.from) }

    // MARK: Selection

    public func selectXValue(at xPosition: CGFloat) { layout.options.x.selectValue?(layout.x.value(at: Double(xPosition))) }
    public func selectYValue(at yPosition: CGFloat) { layout.options.y.selectValue?(layout.y.value(at: Double(yPosition))) }
    public func selectXRange(from: CGFloat, to: CGFloat) { layout.options.x.selectRange?(ends(layout.x, from, to)) }
    public func selectYRange(from: CGFloat, to: CGFloat) { layout.options.y.selectRange?(ends(layout.y, from, to)) }
    private func ends(_ scale: AxisScale, _ from: CGFloat, _ to: CGFloat) -> (PlotValue, PlotValue)? {
        guard let a = scale.value(at: Double(from)), let b = scale.value(at: Double(to)) else { return nil }
        return (a, b)
    }

    /// The angle of a point of the plot from the top of the pie, clockwise.
    public func angle(at position: CGPoint) -> Angle {
        let center = layout.pie.center, turned = atan2(position.x - center.x, center.y - position.y)
        return .radians(turned < 0 ? turned + 2 * .pi : turned)
    }
    public func value<P: Plottable>(atAngle angle: Angle, as: P.Type = P.self) -> P? { layout.value(atPart: angle.radians / (2 * .pi)).flatMap(P.from) }
    public func selectAngleValue(at angle: Angle) { layout.options.selectAngle?(layout.value(atPart: angle.radians / (2 * .pi))) }
}
