import AtomicUI
import Foundation

/// How marks at the same place go one over another (`Charts.MarkStackingMethod`).
public struct MarkStackingMethod: Equatable, Sendable, CustomStringConvertible {
    enum Storage: String { case standard, normalized, center, unstacked }
    let storage: Storage

    /// Each one from the end of the one before.
    public static let standard = MarkStackingMethod(storage: .standard)
    /// As parts of a hundred.
    public static let normalized = MarkStackingMethod(storage: .normalized)
    /// Around zero.
    public static let center = MarkStackingMethod(storage: .center)
    /// All of them from zero.
    public static let unstacked = MarkStackingMethod(storage: .unstacked)
    public var description: String { storage.rawValue }
}

/// How broad a mark is (`Charts.MarkDimension`).
public struct MarkDimension: ExpressibleByFloatLiteral, ExpressibleByIntegerLiteral, Sendable, CustomStringConvertible {
    enum Storage { case automatic, fixed(CGFloat), ratio(CGFloat), inset(CGFloat) }
    let storage: Storage

    public static let automatic = MarkDimension(storage: .automatic)
    /// A part of the room there is.
    public static func ratio(_ value: CGFloat) -> MarkDimension { MarkDimension(storage: .ratio(value)) }
    /// The room there is but for `value` at each side.
    public static func inset(_ value: CGFloat) -> MarkDimension { MarkDimension(storage: .inset(value)) }
    public static func fixed(_ value: CGFloat) -> MarkDimension { MarkDimension(storage: .fixed(value)) }

    init(storage: Storage) { self.storage = storage }
    public init(floatLiteral value: Double) { self = .fixed(value) }
    public init(integerLiteral value: Int) { self = .fixed(CGFloat(value)) }

    public var description: String { "\(storage)" }

    /// The part of `room` it takes up; `ratio` is what the automatic one takes.
    func span(in room: ClosedRange<Double>, ratio: Double = 0.7) -> ClosedRange<Double> {
        let middle = (room.lowerBound + room.upperBound) / 2, length = room.upperBound - room.lowerBound
        let half = switch storage {
        case .automatic: length * ratio / 2
        case .fixed(let value): Double(value) / 2
        case .ratio(let value): length * Double(value) / 2
        case .inset(let value): length / 2 - Double(value)
        }
        return (middle - max(half, 0))...(middle + max(half, 0))
    }

    /// The radius it says, of a pie of `radius`.
    func radius(of radius: Double, automatic: Double) -> Double {
        switch storage {
        case .automatic: automatic
        case .fixed(let value): Double(value)
        case .ratio(let value): radius * Double(value)
        case .inset(let value): radius - Double(value)
        }
    }
}

/// Where a mark is along one of the axes.
enum Place {
    case at(Datum)
    case between(Datum, Datum)
    /// From a point of the plot to another, or to its ends.
    case points(CGFloat?, CGFloat?)

    var data: [Datum] {
        switch self {
        case .at(let datum): [datum]
        case .between(let start, let end): [start, end]
        case .points: []
        }
    }
    var datum: Datum? { if case .at(let datum) = self { datum } else { nil } }
}

/// What a value of the data chooses of a scale, with its name.
struct Keyed {
    var datum: Datum
    var key: PlotValue { datum.value }
}

/// A view beside a mark.
struct Annotation {
    var position: AnnotationPosition
    var alignment: Alignment
    var spacing: CGFloat?
    var content: @MainActor (AnnotationContext) -> AnyView
    /// How tall it is, when it is a text.
    var text: Text?
}

/// One mark, with all that was said about it.
struct Mark {
    enum Kind { case bar, line, point, area, rule, rectangle, sector }

    var kind: Kind
    var x = Place.points(nil, nil)
    var y = Place.points(nil, nil)
    var width = MarkDimension.automatic
    var height = MarkDimension.automatic
    var stacking = MarkStackingMethod.unstacked
    var series: PlotValue?
    var innerRadius = MarkDimension.automatic
    var outerRadius = MarkDimension.automatic
    var angularInset: CGFloat = 0
    /// Its place among others of one function, which make a single line.
    var function: Int?

    var style: AnyShapeStyle?
    var styleKey: Keyed?
    var alignsWithPlot = false
    var opacity = 1.0
    var lineStyle: StrokeStyle?
    var lineKey: Keyed?
    var symbol: AnyChartSymbolShape?
    var symbolView: AnyView?
    var symbolKey: Keyed?
    var symbolSize: CGSize?
    var symbolArea: CGFloat?
    var symbolSizeKey: Keyed?
    var position: Keyed?
    var positionAxis: Axis?
    var positionSpan = MarkDimension.automatic
    var interpolation: InterpolationMethod?
    var cornerRadius: CGFloat?
    var cornerStyle = RoundedCornerStyle.continuous
    var offset = EdgeInsets()
    var clip: AnyShape?
    var blur: CGFloat = 0
    var shadow: (color: Color, radius: CGFloat, x: CGFloat, y: CGFloat)?
    var zIndex = 0.0
    var annotations: [Annotation] = []

    /// Whether its length is along x: bars of numbers beside names.
    var isHorizontal: Bool {
        switch kind {
        case .bar:
            if case .between = x { return true }
            if case .points = x { return true }
            guard let x = x.datum, case .number = x.value, x.end == nil else { return false }
            guard let y = y.datum else { return false }
            if case .number = y.value { return y.end != nil }
            return true
        case .area: if case .between = x { return true } else { return false }
        default: return false
        }
    }

    /// What it belongs to: the marks of a line or an area with the same one go together.
    var group: [PlotValue?] { [series, styleKey?.key, symbolKey?.key, lineKey?.key, position?.key, function.map { .number(Double($0)) }] }
}

/// Marks after telling them something.
struct ModifiedChartContent<Content: ChartContent>: PrimitiveChartContent {
    let content: Content
    let change: (inout Mark) -> Void

    static func _collect(_ content: Self, into marks: inout _ChartMarks) {
        let first = marks.items.count
        Content._collect(content.content, into: &marks)
        for index in marks.items.indices.dropFirst(first) { content.change(&marks.items[index]) }
    }
}

extension ChartContent {
    func changing(_ change: @escaping (inout Mark) -> Void) -> some ChartContent { ModifiedChartContent(content: self, change: change) }

    /// Tells the marks something, unless they were told already nearer to them.
    func setting<Value>(_ path: WritableKeyPath<Mark, Value?>, _ value: Value) -> some ChartContent {
        changing { if $0[keyPath: path] == nil { $0[keyPath: path] = value } }
    }

    public func foregroundStyle<S: ShapeStyle>(_ style: S) -> some ChartContent {
        let style = AnyShapeStyle(style)
        return changing { if $0.style == nil, $0.styleKey == nil { $0.style = style } }
    }

    /// Gives each value a style of the scale, and tells them apart in the legend.
    public func foregroundStyle<D: Plottable>(by value: PlottableValue<D>) -> some ChartContent {
        changing { if $0.style == nil, $0.styleKey == nil { $0.styleKey = Keyed(datum: value.datum) } }
    }

    /// Whether gradients go across the plot and not across each mark.
    public func alignsMarkStylesWithPlotArea(_ aligns: Bool = true) -> some ChartContent { changing { $0.alignsWithPlot = aligns } }

    public func opacity(_ value: Double) -> some ChartContent { changing { $0.opacity *= value } }

    public func lineStyle(_ style: StrokeStyle) -> some ChartContent { setting(\.lineStyle, style) }
    public func lineStyle<D: Plottable>(by value: PlottableValue<D>) -> some ChartContent { setting(\.lineKey, Keyed(datum: value.datum)) }

    public func symbol<S: ChartSymbolShape>(_ symbol: S) -> some ChartContent { setting(\.symbol, AnyChartSymbolShape(symbol)) }
    public func symbol<D: Plottable>(by value: PlottableValue<D>) -> some ChartContent { setting(\.symbolKey, Keyed(datum: value.datum)) }
    /// Shows a view at each point.
    public func symbol<V: View>(@ViewBuilder symbol: () -> V) -> some ChartContent { setting(\.symbolView, AnyView(symbol())) }

    /// The area of the symbols.
    public func symbolSize(_ area: CGFloat) -> some ChartContent { setting(\.symbolArea, area) }
    public func symbolSize(_ size: CGSize) -> some ChartContent { setting(\.symbolSize, size) }
    public func symbolSize<D: Plottable>(by value: PlottableValue<D>) -> some ChartContent { setting(\.symbolSizeKey, Keyed(datum: value.datum)) }

    /// Puts the marks of each value beside the others.
    public func position<P: Plottable>(by value: PlottableValue<P>, axis: Axis? = nil, span: MarkDimension = .automatic) -> some ChartContent {
        changing {
            guard $0.position == nil else { return }
            ($0.position, $0.positionAxis, $0.positionSpan) = (Keyed(datum: value.datum), axis, span)
        }
    }

    public func interpolationMethod(_ method: InterpolationMethod) -> some ChartContent { setting(\.interpolation, method) }

    public func cornerRadius(_ radius: CGFloat, style: RoundedCornerStyle = .continuous) -> some ChartContent {
        changing { if $0.cornerRadius == nil { ($0.cornerRadius, $0.cornerStyle) = (radius, style) } }
    }

    public func offset(x: CGFloat = 0, y: CGFloat = 0) -> some ChartContent { offset(xStart: x, xEnd: x, yStart: y, yEnd: y) }
    public func offset(_ value: CGSize) -> some ChartContent { offset(x: value.width, y: value.height) }
    public func offset(x: CGFloat = 0, yStart: CGFloat = 0, yEnd: CGFloat = 0) -> some ChartContent {
        offset(xStart: x, xEnd: x, yStart: yStart, yEnd: yEnd)
    }
    public func offset(xStart: CGFloat = 0, xEnd: CGFloat = 0, y: CGFloat = 0) -> some ChartContent {
        offset(xStart: xStart, xEnd: xEnd, yStart: y, yEnd: y)
    }
    public func offset(xStart: CGFloat = 0, xEnd: CGFloat = 0, yStart: CGFloat = 0, yEnd: CGFloat = 0) -> some ChartContent {
        changing {
            $0.offset.leading += xStart
            $0.offset.trailing += xEnd
            $0.offset.top += yStart
            $0.offset.bottom += yEnd
        }
    }

    /// Draws only what is inside of `shape`, in the bounds of each mark.
    public func clipShape(_ shape: some Shape, style: FillStyle = FillStyle()) -> some ChartContent { setting(\.clip, AnyShape(shape)) }

    public func blur(radius: CGFloat) -> some ChartContent { changing { $0.blur += radius } }

    public func shadow(color: Color = Color(.sRGBLinear, white: 0, opacity: 0.33), radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> some ChartContent {
        changing { if $0.shadow == nil { $0.shadow = (color, radius, x, y) } }
    }

    /// Draws the marks over the ones with a lower value.
    public func zIndex(_ value: Double) -> some ChartContent { changing { $0.zIndex += value } }
}

// MARK: Annotations

/// The side of a mark a view goes to (`Charts.AnnotationPosition`).
public struct AnnotationPosition: Equatable, Sendable {
    enum Storage { case automatic, overlay, top, bottom, leading, trailing, topLeading, topTrailing, bottomLeading, bottomTrailing }
    let storage: Storage

    public static let automatic = AnnotationPosition(storage: .automatic)
    public static let overlay = AnnotationPosition(storage: .overlay)
    public static let top = AnnotationPosition(storage: .top)
    public static let bottom = AnnotationPosition(storage: .bottom)
    public static let leading = AnnotationPosition(storage: .leading)
    public static let trailing = AnnotationPosition(storage: .trailing)
    public static let topLeading = AnnotationPosition(storage: .topLeading)
    public static let topTrailing = AnnotationPosition(storage: .topTrailing)
    public static let bottomLeading = AnnotationPosition(storage: .bottomLeading)
    public static let bottomTrailing = AnnotationPosition(storage: .bottomTrailing)

    var isAbove: Bool { [.automatic, .top, .topLeading, .topTrailing].contains(storage) }
    var isBelow: Bool { [.bottom, .bottomLeading, .bottomTrailing].contains(storage) }
    var isBefore: Bool { [.leading, .topLeading, .bottomLeading].contains(storage) }
    var isAfter: Bool { [.trailing, .topTrailing, .bottomTrailing].contains(storage) }
}

/// What a view beside a mark knows of it (`Charts.AnnotationContext`).
public struct AnnotationContext {
    public let targetSize: CGSize
}

extension ChartContent {
    /// Shows a view beside each mark.
    public func annotation<C: View>(
        position: AnnotationPosition = .automatic, alignment: Alignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C
    ) -> some ChartContent {
        let view = content()
        let annotation = Annotation(position: position, alignment: alignment, spacing: spacing, content: { _ in AnyView(view) }, text: AtomicChart.text(in: view))
        return changing { $0.annotations.append(annotation) }
    }

    public func annotation<C: View>(
        position: AnnotationPosition = .automatic, alignment: Alignment = .center, spacing: CGFloat? = nil,
        @ViewBuilder content: @escaping (AnnotationContext) -> C
    ) -> some ChartContent {
        let annotation = Annotation(position: position, alignment: alignment, spacing: spacing, content: { AnyView(content($0)) })
        return changing { $0.annotations.append(annotation) }
    }
}
