import AtomicUI
import Foundation

/// How values become places (`Charts.ScaleType`).
public struct ScaleType: Sendable {
    enum Storage: Equatable { case linear, log, date, category, power(Double), symmetricLog(Double) }
    let storage: Storage

    public static let linear = ScaleType(storage: .linear)
    public static let log = ScaleType(storage: .log)
    public static let date = ScaleType(storage: .date)
    public static let category = ScaleType(storage: .category)
    public static func power(exponent: Double) -> ScaleType { ScaleType(storage: .power(exponent)) }
    public static let squareRoot = power(exponent: 0.5)
    public static func symmetricLog(slopeAtZero: Double) -> ScaleType { ScaleType(storage: .symmetricLog(slopeAtZero)) }
    public static let symmetricLog = symmetricLog(slopeAtZero: 1)

    func forward(_ value: Double) -> Double {
        switch storage {
        case .log: log10(value)
        case .power(let exponent): value < 0 ? -pow(-value, exponent) : pow(value, exponent)
        case .symmetricLog(let slope): value < 0 ? -log10(1 - value * slope) : log10(1 + value * slope)
        default: value
        }
    }

    func backward(_ value: Double) -> Double {
        switch storage {
        case .log: pow(10, value)
        case .power(let exponent): value < 0 ? -pow(-value, 1 / exponent) : pow(value, 1 / exponent)
        case .symmetricLog(let slope): value < 0 ? -(pow(10, -value) - 1) / slope : (pow(10, value) - 1) / slope
        default: value
        }
    }
}

// MARK: Domains

public enum _ScaleDomainValues {
    case values(_ScaleValues)
    case automatic(includesZero: Bool?, reversed: Bool?, change: ((_ScaleValues) -> _ScaleValues)?)
}

/// Values of a scale.
public struct _ScaleValues {
    var values: [PlotValue]
}

/// The values a scale goes over (`Charts.ScaleDomain`).
public protocol ScaleDomain {
    var _scaleDomain: _ScaleDomainValues { get }
}

extension ClosedRange: ScaleDomain where Bound: Plottable {
    public var _scaleDomain: _ScaleDomainValues { .values(_ScaleValues(values: [lowerBound.plotValue, upperBound.plotValue])) }
}
extension Array: ScaleDomain where Element: Plottable {
    public var _scaleDomain: _ScaleDomainValues { .values(_ScaleValues(values: map(\.plotValue))) }
}
extension ArraySlice: ScaleDomain where Element: Plottable {
    public var _scaleDomain: _ScaleDomainValues { .values(_ScaleValues(values: map(\.plotValue))) }
}

/// The values the marks have (`Charts.AutomaticScaleDomain`).
public struct AutomaticScaleDomain: ScaleDomain {
    public let _scaleDomain: _ScaleDomainValues
}

extension ScaleDomain where Self == AutomaticScaleDomain {
    public static var automatic: AutomaticScaleDomain { automatic() }
    public static func automatic(includesZero: Bool? = nil, reversed: Bool? = nil) -> AutomaticScaleDomain {
        AutomaticScaleDomain(_scaleDomain: .automatic(includesZero: includesZero, reversed: reversed, change: nil))
    }
    /// The values of the marks, after `modifyInferredDomain` changes them.
    public static func automatic<DataValue: Plottable>(
        includesZero: Bool? = nil, reversed: Bool? = nil, dataType: DataValue.Type, modifyInferredDomain: @escaping (inout [DataValue]) -> Void
    ) -> AutomaticScaleDomain {
        AutomaticScaleDomain(_scaleDomain: .automatic(includesZero: includesZero, reversed: reversed) { inferred in
            var values = inferred.values.compactMap(DataValue.from)
            modifyInferredDomain(&values)
            return _ScaleValues(values: values.map(\.plotValue))
        })
    }
}

// MARK: Ranges

/// What the values of a scale become (`Charts.ScaleRange`).
public protocol ScaleRange {
    associatedtype VisualValue
    var _scaleRange: [VisualValue] { get }
}

public enum _PositionRange {
    case plot(start: CGFloat, end: CGFloat)
    case points(CGFloat, CGFloat)
}

/// The places the values of a scale become (`Charts.PositionScaleRange`).
public protocol PositionScaleRange: ScaleRange where VisualValue == CGFloat {
    var _positionRange: _PositionRange { get }
}

extension PositionScaleRange {
    public var _positionRange: _PositionRange { .points(_scaleRange.first ?? 0, _scaleRange.last ?? 0) }
}

extension ClosedRange: ScaleRange where Bound: BinaryFloatingPoint {
    public typealias VisualValue = Bound
    public var _scaleRange: [Bound] { [lowerBound, upperBound] }
}
extension ClosedRange: PositionScaleRange where Bound == CGFloat {}
extension Array: ScaleRange {
    public typealias VisualValue = Element
    public var _scaleRange: [Element] { self }
}
extension Array: PositionScaleRange where Element == CGFloat {}
extension ArraySlice: ScaleRange {
    public typealias VisualValue = Element
    public var _scaleRange: [Element] { Array(self) }
}
extension ArraySlice: PositionScaleRange where Element == CGFloat {}
extension Gradient: ScaleRange {
    public typealias VisualValue = Color
    public var _scaleRange: [Color] { stops.map(\.color) }
}

/// All of the plot, but for some room at its ends (`Charts.PlotDimensionScaleRange`).
public struct PlotDimensionScaleRange: PositionScaleRange {
    let start: CGFloat, end: CGFloat
    public var _scaleRange: [CGFloat] { [] }
    public var _positionRange: _PositionRange { .plot(start: start, end: end) }
}

extension PositionScaleRange where Self == PlotDimensionScaleRange {
    public static var plotDimension: PlotDimensionScaleRange { plotDimension() }
    public static func plotDimension(padding: CGFloat) -> PlotDimensionScaleRange { plotDimension(startPadding: padding, endPadding: padding) }
    public static func plotDimension(startPadding: CGFloat = 0, endPadding: CGFloat = 0) -> PlotDimensionScaleRange {
        PlotDimensionScaleRange(start: startPadding, end: endPadding)
    }
}

// MARK: Scales

/// Places values along one axis of the plot, from its leading or bottom end; names go down from the top.
struct AxisScale {
    enum Kind { case number, date, category }

    var kind: Kind
    var type = ScaleType.linear
    /// The ends of the domain, in the order they are shown.
    var low = 0.0, high = 1.0
    var categories: [String] = []
    /// Where the domain starts and ends.
    var start = 0.0, end = 1.0
    var isInteger = false
    /// Nothing is along this axis.
    var isEmpty = false

    var range: ClosedRange<Double> { min(low, high)...max(low, high) }

    func position(_ value: PlotValue) -> Double? {
        guard !isEmpty else { return nil }
        if case .category(let name) = value {
            guard kind == .category else { return nil }
            return band(name).map { ($0.lowerBound + $0.upperBound) / 2 }
        }
        guard kind != .category, let amount = value.amount else { return nil }
        let from = type.forward(low), to = type.forward(high)
        guard to != from else { return (start + end) / 2 }
        return start + (type.forward(amount) - from) / (to - from) * (end - start)
    }

    /// The room of a category.
    func band(_ name: String) -> ClosedRange<Double>? {
        guard let index = categories.firstIndex(of: name) else { return nil }
        let size = (end - start) / Double(categories.count), first = start + size * Double(index)
        return min(first, first + size)...max(first, first + size)
    }

    /// The room a value takes up by itself, or none if it is a point.
    func room(_ datum: Datum) -> ClosedRange<Double>? {
        if case .category(let name) = datum.value { return band(name) }
        guard let end = datum.end, let a = position(datum.value), let b = position(end) else { return nil }
        return min(a, b)...max(a, b)
    }

    func value(at position: Double) -> PlotValue? {
        guard end != start else { return nil }
        let part = (position - start) / (end - start)
        guard kind != .category else {
            let index = Int((part * Double(categories.count)).rounded(.down))
            return categories.indices.contains(index) ? .category(categories[index]) : nil
        }
        let from = type.forward(low), to = type.forward(high), amount = type.backward(from + part * (to - from))
        return kind == .date ? .date(Date(timeIntervalSinceReferenceDate: amount)) : .number(amount)
    }

    var domain: [PlotValue] {
        guard !isEmpty else { return [] }
        return switch kind {
        case .category: categories.map { .category($0) }
        case .number: [.number(low), .number(high)]
        case .date: [low, high].map { .date(Date(timeIntervalSinceReferenceDate: $0)) }
        }
    }
}

/// What was asked of the scale of an axis.
struct AxisScaleOptions {
    var domain: _ScaleDomainValues?
    var range = _PositionRange.plot(start: 0, end: 0)
    var type: ScaleType?
}

/// Gives something to each value: a style, a symbol, a size.
struct VisualScale<Visual> {
    var domain: [PlotValue]?
    var values: [Visual]?
    var map: ((PlotValue) -> Visual?)?

    /// What `value` gets, of the ones `found` in the marks.
    func callAsFunction(_ value: PlotValue, among found: [PlotValue], defaults: [Visual]) -> Visual? {
        if let mapped = map?(value) { return mapped }
        let values = values ?? defaults
        guard !values.isEmpty, let index = (domain ?? found).firstIndex(of: value) else { return nil }
        return values[index % values.count]
    }

    /// The part along the domain where a number is.
    func part(_ number: Double, among found: [PlotValue]) -> Double {
        let numbers = (domain ?? found).compactMap(\.amount)
        guard let low = domain == nil ? numbers.min() : numbers.first, let high = domain == nil ? numbers.max() : numbers.last, low != high else { return 1 }
        return min(max((number - low) / (high - low), 0), 1)
    }
}

extension ScaleDomain {
    var values: [PlotValue]? { if case .values(let values) = _scaleDomain { values.values } else { nil } }
}

extension View {
    fileprivate func charting(_ change: @escaping (inout ChartOptions) -> Void) -> some View {
        transformEnvironment(\._chartOptions, transform: change)
    }

    // MARK: x and y

    public func chartXScale<Domain: ScaleDomain, Range: PositionScaleRange>(domain: Domain, range: Range, type: ScaleType? = nil) -> some View {
        charting { $0.x.scale = AxisScaleOptions(domain: domain._scaleDomain, range: range._positionRange, type: type) }
    }
    public func chartXScale<Domain: ScaleDomain>(domain: Domain, type: ScaleType? = nil) -> some View {
        charting { $0.x.scale = AxisScaleOptions(domain: domain._scaleDomain, type: type) }
    }
    public func chartXScale<Range: PositionScaleRange>(range: Range, type: ScaleType? = nil) -> some View {
        charting { $0.x.scale = AxisScaleOptions(range: range._positionRange, type: type) }
    }
    public func chartXScale(type: ScaleType? = nil) -> some View { charting { $0.x.scale = AxisScaleOptions(type: type) } }

    public func chartYScale<Domain: ScaleDomain, Range: PositionScaleRange>(domain: Domain, range: Range, type: ScaleType? = nil) -> some View {
        charting { $0.y.scale = AxisScaleOptions(domain: domain._scaleDomain, range: range._positionRange, type: type) }
    }
    public func chartYScale<Domain: ScaleDomain>(domain: Domain, type: ScaleType? = nil) -> some View {
        charting { $0.y.scale = AxisScaleOptions(domain: domain._scaleDomain, type: type) }
    }
    public func chartYScale<Range: PositionScaleRange>(range: Range, type: ScaleType? = nil) -> some View {
        charting { $0.y.scale = AxisScaleOptions(range: range._positionRange, type: type) }
    }
    public func chartYScale(type: ScaleType? = nil) -> some View { charting { $0.y.scale = AxisScaleOptions(type: type) } }

    // MARK: Styles

    public func chartForegroundStyleScale<Domain: ScaleDomain, Range: ScaleRange>(domain: Domain, range: Range, type: ScaleType? = nil) -> some View
    where Range.VisualValue: ShapeStyle {
        charting { $0.styles = VisualScale(domain: domain.values, values: range._scaleRange.map { AnyShapeStyle($0) }) }
    }
    public func chartForegroundStyleScale<Domain: ScaleDomain>(domain: Domain, type: ScaleType? = nil) -> some View {
        charting { $0.styles = VisualScale(domain: domain.values) }
    }
    public func chartForegroundStyleScale<Range: ScaleRange>(range: Range, type: ScaleType? = nil) -> some View where Range.VisualValue: ShapeStyle {
        charting { $0.styles = VisualScale(values: range._scaleRange.map { AnyShapeStyle($0) }) }
    }
    public func chartForegroundStyleScale<DataValue: Plottable, S: ShapeStyle>(_ mapping: KeyValuePairs<DataValue, S>) -> some View {
        charting { $0.styles = VisualScale(domain: mapping.map { $0.key.plotValue }, values: mapping.map { AnyShapeStyle($0.value) }) }
    }
    public func chartForegroundStyleScale<Domain: Collection, S: ShapeStyle>(domain: Domain, mapping: @escaping (Domain.Element) -> S) -> some View
    where Domain.Element: Plottable {
        charting { $0.styles = VisualScale(domain: domain.map(\.plotValue), values: domain.map { AnyShapeStyle(mapping($0)) }) }
    }
    public func chartForegroundStyleScale<DataValue: Plottable, S: ShapeStyle>(mapping: @escaping (DataValue) -> S) -> some View {
        charting { $0.styles = VisualScale(map: { DataValue.from($0).map { AnyShapeStyle(mapping($0)) } }) }
    }

    // MARK: Symbols

    public func chartSymbolScale<Domain: ScaleDomain, Range: ScaleRange>(domain: Domain, range: Range) -> some View where Range.VisualValue: ChartSymbolShape {
        charting { $0.symbols = VisualScale(domain: domain.values, values: range._scaleRange.map { AnyChartSymbolShape($0) }) }
    }
    @_disfavoredOverload
    public func chartSymbolScale<Domain: ScaleDomain>(domain: Domain, range: [any ChartSymbolShape]) -> some View {
        charting { $0.symbols = VisualScale(domain: domain.values, values: range.map { AnyChartSymbolShape($0) }) }
    }
    public func chartSymbolScale<Domain: ScaleDomain>(domain: Domain) -> some View { charting { $0.symbols = VisualScale(domain: domain.values) } }
    public func chartSymbolScale<Range: ScaleRange>(range: Range) -> some View where Range.VisualValue: ChartSymbolShape {
        charting { $0.symbols = VisualScale(values: range._scaleRange.map { AnyChartSymbolShape($0) }) }
    }
    @_disfavoredOverload
    public func chartSymbolScale(range: [any ChartSymbolShape]) -> some View {
        charting { $0.symbols = VisualScale(values: range.map { AnyChartSymbolShape($0) }) }
    }
    public func chartSymbolScale<DataValue: Plottable, S: ChartSymbolShape>(_ mapping: KeyValuePairs<DataValue, S>) -> some View {
        charting { $0.symbols = VisualScale(domain: mapping.map { $0.key.plotValue }, values: mapping.map { AnyChartSymbolShape($0.value) }) }
    }
    @_disfavoredOverload
    public func chartSymbolScale<DataValue: Plottable>(_ mapping: KeyValuePairs<DataValue, any ChartSymbolShape>) -> some View {
        charting { $0.symbols = VisualScale(domain: mapping.map { $0.key.plotValue }, values: mapping.map { AnyChartSymbolShape($0.value) }) }
    }
    public func chartSymbolScale<DataValue: Plottable, S: ChartSymbolShape>(mapping: @escaping (DataValue) -> S) -> some View {
        charting { $0.symbols = VisualScale(map: { DataValue.from($0).map { AnyChartSymbolShape(mapping($0)) } }) }
    }

    // MARK: Lines

    public func chartLineStyleScale<Domain: ScaleDomain, Range: ScaleRange>(domain: Domain, range: Range) -> some View where Range.VisualValue == StrokeStyle {
        charting { $0.lines = VisualScale(domain: domain.values, values: range._scaleRange) }
    }
    public func chartLineStyleScale<Domain: ScaleDomain>(domain: Domain) -> some View { charting { $0.lines = VisualScale(domain: domain.values) } }
    public func chartLineStyleScale<Range: ScaleRange>(range: Range) -> some View where Range.VisualValue == StrokeStyle {
        charting { $0.lines = VisualScale(values: range._scaleRange) }
    }
    public func chartLineStyleScale<DataValue: Plottable>(_ mapping: KeyValuePairs<DataValue, StrokeStyle>) -> some View {
        charting { $0.lines = VisualScale(domain: mapping.map { $0.key.plotValue }, values: mapping.map(\.value)) }
    }
    public func chartLineStyleScale<DataValue: Plottable>(mapping: @escaping (DataValue) -> StrokeStyle) -> some View {
        charting { $0.lines = VisualScale(map: { DataValue.from($0).map(mapping) }) }
    }

    // MARK: Sizes

    public func chartSymbolSizeScale<Domain: ScaleDomain, Range: ScaleRange>(domain: Domain, range: Range, type: ScaleType? = nil) -> some View
    where Range.VisualValue == CGFloat {
        charting { $0.sizes = VisualScale(domain: domain.values, values: range._scaleRange) }
    }
    public func chartSymbolSizeScale<Domain: ScaleDomain>(domain: Domain, type: ScaleType? = nil) -> some View {
        charting { $0.sizes = VisualScale(domain: domain.values) }
    }
    public func chartSymbolSizeScale<Range: ScaleRange>(range: Range, type: ScaleType? = nil) -> some View where Range.VisualValue == CGFloat {
        charting { $0.sizes = VisualScale(values: range._scaleRange) }
    }
    public func chartSymbolSizeScale<DataValue: Plottable>(_ mapping: KeyValuePairs<DataValue, CGFloat>) -> some View {
        charting { $0.sizes = VisualScale(domain: mapping.map { $0.key.plotValue }, values: mapping.map(\.value)) }
    }
    public func chartSymbolSizeScale<DataValue: Plottable>(mapping: @escaping (DataValue) -> CGFloat) -> some View {
        charting { $0.sizes = VisualScale(map: { DataValue.from($0).map(mapping) }) }
    }

    // MARK: Axes

    public func chartXAxis(_ visibility: Visibility) -> some View { charting { $0.x.visibility = visibility } }
    public func chartYAxis(_ visibility: Visibility) -> some View { charting { $0.y.visibility = visibility } }
    public func chartXAxis<Content: AxisContent>(@AxisContentBuilder content: () -> Content) -> some View {
        let marks = content().collected
        return charting { $0.x.marks = marks }
    }
    public func chartYAxis<Content: AxisContent>(@AxisContentBuilder content: () -> Content) -> some View {
        let marks = content().collected
        return charting { $0.y.marks = marks }
    }

    public func chartXAxisLabel<C: View>(
        position: AnnotationPosition = .automatic, alignment: Alignment? = nil, spacing: CGFloat? = nil, @ViewBuilder content: () -> C
    ) -> some View {
        let view = content()
        let title = AxisTitle(position: position, alignment: alignment, spacing: spacing, view: AnyView(view), text: AtomicChart.text(in: view))
        return charting { $0.x.titles.append(title) }
    }
    public func chartXAxisLabel(
        _ labelKey: LocalizedStringKey, position: AnnotationPosition = .automatic, alignment: Alignment? = nil, spacing: CGFloat? = nil
    ) -> some View { chartXAxisLabel(position: position, alignment: alignment, spacing: spacing) { Text(labelKey) } }
    @_disfavoredOverload
    public func chartXAxisLabel<S: StringProtocol>(
        _ label: S, position: AnnotationPosition = .automatic, alignment: Alignment? = nil, spacing: CGFloat? = nil
    ) -> some View { chartXAxisLabel(position: position, alignment: alignment, spacing: spacing) { Text(label) } }

    public func chartYAxisLabel<C: View>(
        position: AnnotationPosition = .automatic, alignment: Alignment? = nil, spacing: CGFloat? = nil, @ViewBuilder content: () -> C
    ) -> some View {
        let view = content()
        let title = AxisTitle(position: position, alignment: alignment, spacing: spacing, view: AnyView(view), text: AtomicChart.text(in: view))
        return charting { $0.y.titles.append(title) }
    }
    public func chartYAxisLabel(
        _ labelKey: LocalizedStringKey, position: AnnotationPosition = .automatic, alignment: Alignment? = nil, spacing: CGFloat? = nil
    ) -> some View { chartYAxisLabel(position: position, alignment: alignment, spacing: spacing) { Text(labelKey) } }
    @_disfavoredOverload
    public func chartYAxisLabel<S: StringProtocol>(
        _ label: S, position: AnnotationPosition = .automatic, alignment: Alignment? = nil, spacing: CGFloat? = nil
    ) -> some View { chartYAxisLabel(position: position, alignment: alignment, spacing: spacing) { Text(label) } }

    // MARK: Legend, plot and layers

    public func chartLegend(_ visibility: Visibility) -> some View { charting { $0.legend.visibility = visibility } }
    public func chartLegend(position: AnnotationPosition = .automatic, alignment: Alignment? = nil, spacing: CGFloat? = nil) -> some View {
        charting { ($0.legend.position, $0.legend.alignment, $0.legend.spacing) = (position, alignment, spacing) }
    }
    public func chartLegend<Content: View>(
        position: AnnotationPosition = .automatic, alignment: Alignment? = nil, spacing: CGFloat? = nil, @ViewBuilder content: () -> Content
    ) -> some View {
        let view = AnyView(content())
        return charting { $0.legend = LegendOptions(position: position, alignment: alignment, spacing: spacing, view: view) }
    }

    /// Changes how the plot looks: what is behind it, its border.
    public func chartPlotStyle<Content: View>(@ViewBuilder content: @escaping (ChartPlotContent) -> Content) -> some View {
        charting { $0.plotStyle = { AnyView(content($0)) } }
    }
    public func chartOverlay<V: View>(alignment: Alignment = .center, @ViewBuilder content: @escaping (ChartProxy) -> V) -> some View {
        charting { $0.overlays.append((alignment, { AnyView(content($0)) })) }
    }
    public func chartBackground<V: View>(alignment: Alignment = .center, @ViewBuilder content: @escaping (ChartProxy) -> V) -> some View {
        charting { $0.backgrounds.append((alignment, { AnyView(content($0)) })) }
    }
    public func chartGesture(_ gesture: @escaping (ChartProxy) -> some Gesture) -> some View {
        charting { $0.gestures.append { AnyView(Color.clear.contentShape(Rectangle()).gesture(gesture($0))) } }
    }

    // MARK: Selection

    public func chartXSelection<P: Plottable>(value: Binding<P?>) -> some View {
        charting { $0.x.selectValue = { value.wrappedValue = $0.flatMap(P.from) } }
    }
    public func chartXSelection<P: Plottable & Comparable>(range: Binding<ClosedRange<P>?>) -> some View {
        charting { $0.x.selectRange = { range.wrappedValue = closed($0) } }
    }
    public func chartYSelection<P: Plottable>(value: Binding<P?>) -> some View {
        charting { $0.y.selectValue = { value.wrappedValue = $0.flatMap(P.from) } }
    }
    public func chartYSelection<P: Plottable & Comparable>(range: Binding<ClosedRange<P>?>) -> some View {
        charting { $0.y.selectRange = { range.wrappedValue = closed($0) } }
    }
    public func chartAngleSelection<P: Plottable>(value: Binding<P?>) -> some View {
        charting { $0.selectAngle = { value.wrappedValue = $0.flatMap(P.from) } }
    }
}

/// The values from one to another, in order.
private func closed<P: Plottable & Comparable>(_ ends: (PlotValue, PlotValue)?) -> ClosedRange<P>? {
    guard let ends, let a = P.from(ends.0), let b = P.from(ends.1) else { return nil }
    return min(a, b)...max(a, b)
}
