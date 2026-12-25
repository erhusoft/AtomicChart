import AtomicUI
import Foundation

/// What an axis shows (`Charts.AxisContent`).
public protocol AxisContent {
    static func _collect(_ content: Self, into axis: inout _AxisContents)
}

/// The marks of an axis.
public struct _AxisContents {
    var marks: [AxisMarksSpec] = []
}

extension AxisContent {
    var collected: [AxisMarksSpec] {
        var contents = _AxisContents()
        Self._collect(self, into: &contents)
        return contents.marks
    }
}

/// One piece at each value of an axis (`Charts.AxisMark`).
public protocol AxisMark {
    static func _collect(_ mark: Self, into pieces: inout _AxisPieces)
}

/// The pieces at a value of an axis.
public struct _AxisPieces {
    var pieces: [AxisPiece] = []
}

struct AxisPiece {
    enum Kind { case grid, tick(AxisTick.Length), label(AxisLabel) }
    var kind: Kind
    var isCentered: Bool?
    var stroke: StrokeStyle?
    var style: AnyShapeStyle?
    var font: Font?
    var offset = CGSize.zero
}

struct AxisLabel {
    enum Content { case automatic, format((PlotValue) -> String?), view(AnyView, Text?) }
    var content = Content.automatic
    var anchor: UnitPoint?
    var collision = AxisValueLabelCollisionResolution.automatic
    var offsetsMarks: Bool?
    var orientation = AxisValueLabelOrientation.automatic
    var horizontalSpacing: CGFloat?
    var verticalSpacing: CGFloat?
}

struct AxisMarksSpec {
    var preset = AxisMarkPreset.automatic
    var position = AxisMarkPosition.automatic
    var values = AxisMarkValues.automatic
    /// The pieces at a value; none for the ones an axis shows by itself.
    var content: ((AxisValue) -> [AxisPiece])?
    var format: ((PlotValue) -> String?)?
    var stroke: StrokeStyle?
}

/// Where the title of an axis goes.
struct AxisTitle {
    var position: AnnotationPosition
    var alignment: Alignment?
    var spacing: CGFloat?
    var view: AnyView
    var text: Text?
}

// MARK: Pieces

/// A line across the plot at a value (`Charts.AxisGridLine`).
public struct AxisGridLine: AxisMark {
    let piece: AxisPiece
    public init(centered: Bool? = nil, stroke: StrokeStyle? = nil) { piece = AxisPiece(kind: .grid, isCentered: centered, stroke: stroke) }
    public static func _collect(_ mark: Self, into pieces: inout _AxisPieces) { pieces.pieces.append(mark.piece) }
}

/// A short line beside the plot (`Charts.AxisTick`).
public struct AxisTick: AxisMark {
    /// How long it is.
    public struct Length: CustomStringConvertible, Sendable {
        enum Storage { case automatic, fixed(CGFloat), label(CGFloat), longestLabel(CGFloat) }
        let storage: Storage
        public static let automatic = Length(storage: .automatic)
        public static let label = label()
        public static func label(extendPastBy: CGFloat = 0) -> Length { Length(storage: .label(extendPastBy)) }
        public static let longestLabel = longestLabel()
        public static func longestLabel(extendPastBy: CGFloat = 0) -> Length { Length(storage: .longestLabel(extendPastBy)) }
        public var description: String { "\(storage)" }
    }

    let piece: AxisPiece
    public init(centered: Bool? = nil, length: Length = .automatic, stroke: StrokeStyle? = nil) {
        piece = AxisPiece(kind: .tick(length), isCentered: centered, stroke: stroke)
    }
    public init(centered: Bool? = nil, length: CGFloat, stroke: StrokeStyle? = nil) {
        self.init(centered: centered, length: Length(storage: .fixed(length)), stroke: stroke)
    }
    public static func _collect(_ mark: Self, into pieces: inout _AxisPieces) { pieces.pieces.append(mark.piece) }
}

public struct AxisValueLabelOrientation: CustomStringConvertible, Equatable, Sendable {
    enum Storage: String { case automatic, horizontal, vertical, verticalReversed }
    let storage: Storage
    public static let automatic = AxisValueLabelOrientation(storage: .automatic)
    public static let horizontal = AxisValueLabelOrientation(storage: .horizontal)
    public static let vertical = AxisValueLabelOrientation(storage: .vertical)
    public static let verticalReversed = AxisValueLabelOrientation(storage: .verticalReversed)
    public var description: String { storage.rawValue }
    var isVertical: Bool { storage == .vertical || storage == .verticalReversed }
}

/// What to do with labels that have no room (`Charts.AxisValueLabelCollisionResolution`).
public struct AxisValueLabelCollisionResolution: CustomStringConvertible, Sendable {
    enum Storage { case automatic, greedy(CGFloat?), disabled }
    let storage: Storage
    public static let automatic = AxisValueLabelCollisionResolution(storage: .automatic)
    /// Leaves out the ones over the ones before.
    public static let greedy = greedy(minimumSpacing: nil)
    public static func greedy(minimumSpacing: CGFloat? = nil) -> AxisValueLabelCollisionResolution {
        AxisValueLabelCollisionResolution(storage: .greedy(minimumSpacing))
    }
    public static let disabled = AxisValueLabelCollisionResolution(storage: .disabled)
    public var description: String { "\(storage)" }
}

/// The value written beside the plot (`Charts.AxisValueLabel`).
public struct AxisValueLabel<Content: View>: AxisMark {
    let piece: AxisPiece

    private init(
        _ content: AxisLabel.Content, _ centered: Bool?, _ anchor: UnitPoint?, _ collision: AxisValueLabelCollisionResolution, _ offsetsMarks: Bool?,
        _ orientation: AxisValueLabelOrientation, _ horizontal: CGFloat?, _ vertical: CGFloat?
    ) {
        piece = AxisPiece(kind: .label(AxisLabel(
            content: content, anchor: anchor, collision: collision, offsetsMarks: offsetsMarks, orientation: orientation,
            horizontalSpacing: horizontal, verticalSpacing: vertical)), isCentered: centered)
    }

    public init(
        centered: Bool? = nil, anchor: UnitPoint? = nil, collisionResolution: AxisValueLabelCollisionResolution = .automatic,
        offsetsMarks: Bool? = nil, orientation: AxisValueLabelOrientation = .automatic, horizontalSpacing: CGFloat? = nil,
        verticalSpacing: CGFloat? = nil
    ) where Content == Never {
        self.init(.automatic, centered, anchor, collisionResolution, offsetsMarks, orientation, horizontalSpacing, verticalSpacing)
    }

    public init(
        centered: Bool? = nil, anchor: UnitPoint? = nil, collisionResolution: AxisValueLabelCollisionResolution = .automatic,
        offsetsMarks: Bool? = nil, orientation: AxisValueLabelOrientation = .automatic, horizontalSpacing: CGFloat? = nil,
        verticalSpacing: CGFloat? = nil, @ViewBuilder content: () -> Content
    ) {
        let view = content()
        self.init(.view(AnyView(view), AtomicChart.text(in: view)), centered, anchor, collisionResolution, offsetsMarks, orientation, horizontalSpacing, verticalSpacing)
    }

    public init(
        _ titleKey: LocalizedStringKey, centered: Bool? = nil, anchor: UnitPoint? = nil,
        collisionResolution: AxisValueLabelCollisionResolution = .automatic, offsetsMarks: Bool? = nil,
        orientation: AxisValueLabelOrientation = .automatic, horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil
    ) where Content == Text {
        self.init(centered: centered, anchor: anchor, collisionResolution: collisionResolution, offsetsMarks: offsetsMarks, orientation: orientation,
                  horizontalSpacing: horizontalSpacing, verticalSpacing: verticalSpacing) { Text(titleKey) }
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(
        _ title: S, centered: Bool? = nil, anchor: UnitPoint? = nil, collisionResolution: AxisValueLabelCollisionResolution = .automatic,
        offsetsMarks: Bool? = nil, orientation: AxisValueLabelOrientation = .automatic, horizontalSpacing: CGFloat? = nil,
        verticalSpacing: CGFloat? = nil
    ) where Content == Text {
        self.init(centered: centered, anchor: anchor, collisionResolution: collisionResolution, offsetsMarks: offsetsMarks, orientation: orientation,
                  horizontalSpacing: horizontalSpacing, verticalSpacing: verticalSpacing) { Text(title) }
    }

    public init<Format: FormatStyle>(
        format: Format, centered: Bool? = nil, anchor: UnitPoint? = nil, collisionResolution: AxisValueLabelCollisionResolution = .automatic,
        offsetsMarks: Bool? = nil, orientation: AxisValueLabelOrientation = .automatic, horizontalSpacing: CGFloat? = nil,
        verticalSpacing: CGFloat? = nil
    ) where Content == Never, Format.FormatInput: Plottable, Format.FormatOutput == String {
        self.init(.format { Format.FormatInput.from($0).map(format.format) }, centered, anchor, collisionResolution, offsetsMarks, orientation,
                  horizontalSpacing, verticalSpacing)
    }

    public static func _collect(_ mark: Self, into pieces: inout _AxisPieces) { pieces.pieces.append(mark.piece) }
}

struct ModifiedAxisMark<Content: AxisMark>: AxisMark {
    let content: Content
    let change: (inout AxisPiece) -> Void
    static func _collect(_ mark: Self, into pieces: inout _AxisPieces) {
        let first = pieces.pieces.count
        Content._collect(mark.content, into: &pieces)
        for index in pieces.pieces.indices.dropFirst(first) { mark.change(&pieces.pieces[index]) }
    }
}

extension AxisMark {
    public func foregroundStyle<S: ShapeStyle>(_ style: S) -> some AxisMark {
        let style = AnyShapeStyle(style)
        return ModifiedAxisMark(content: self) { if $0.style == nil { $0.style = style } }
    }
    public func font(_ font: Font?) -> some AxisMark { ModifiedAxisMark(content: self) { if $0.font == nil { $0.font = font } } }
    public func offset(x: CGFloat = 0, y: CGFloat = 0) -> some AxisMark { offset(CGSize(width: x, height: y)) }
    public func offset(_ offset: CGSize) -> some AxisMark {
        ModifiedAxisMark(content: self) { $0.offset = CGSize(width: $0.offset.width + offset.width, height: $0.offset.height + offset.height) }
    }
}

// MARK: Marks

/// A value of an axis (`Charts.AxisValue`).
public struct AxisValue: Sendable {
    let value: PlotValue
    /// Its place among the ones the axis shows.
    public let index: Int
    /// How many the axis shows.
    public let count: Int

    /// The value as one of the data.
    public func `as`<P: Plottable>(_ type: P.Type) -> P? { P.from(value) }
}

/// The values an axis shows (`Charts.AxisMarkValues`).
public struct AxisMarkValues: CustomStringConvertible {
    enum Storage {
        case automatic(count: Int?, minimumStride: Double)
        case stride(Double)
        case dates(DateTicks, Calendar?)
        case values([PlotValue])
    }
    var storage: Storage
    var roundsLower: Bool?
    var roundsUpper: Bool?

    public static var automatic: AxisMarkValues { automatic() }
    public static func automatic(desiredCount: Int? = nil, roundLowerBound: Bool? = nil, roundUpperBound: Bool? = nil) -> AxisMarkValues {
        AxisMarkValues(storage: .automatic(count: desiredCount, minimumStride: 0), roundsLower: roundLowerBound, roundsUpper: roundUpperBound)
    }
    public static func automatic<P: BinaryFloatingPoint>(
        minimumStride: P, desiredCount: Int? = nil, roundLowerBound: Bool? = nil, roundUpperBound: Bool? = nil
    ) -> AxisMarkValues {
        AxisMarkValues(storage: .automatic(count: desiredCount, minimumStride: Double(minimumStride)), roundsLower: roundLowerBound, roundsUpper: roundUpperBound)
    }
    /// Every `count` of a unit of the calendar.
    public static func stride(
        by component: Calendar.Component, count: Int = 1, roundLowerBound: Bool? = nil, roundUpperBound: Bool? = nil, calendar: Calendar? = nil
    ) -> AxisMarkValues {
        AxisMarkValues(storage: .dates(DateTicks(unit: component, count: count), calendar), roundsLower: roundLowerBound, roundsUpper: roundUpperBound)
    }
    public static func stride<P: BinaryFloatingPoint>(by stepSize: P, roundLowerBound: Bool? = nil, roundUpperBound: Bool? = nil) -> AxisMarkValues {
        AxisMarkValues(storage: .stride(Double(stepSize)), roundsLower: roundLowerBound, roundsUpper: roundUpperBound)
    }
    public var description: String { "\(storage)" }
}

public struct AxisMarkPreset: CustomStringConvertible, Equatable, Sendable {
    enum Storage: String { case automatic, extended, aligned, inset }
    let storage: Storage
    public static let automatic = AxisMarkPreset(storage: .automatic)
    /// Lines that go on beside the labels.
    public static let extended = AxisMarkPreset(storage: .extended)
    /// The first and the last label within the plot.
    public static let aligned = AxisMarkPreset(storage: .aligned)
    /// Labels inside of the plot.
    public static let inset = AxisMarkPreset(storage: .inset)
    public var description: String { storage.rawValue }
}

public struct AxisMarkPosition: CustomStringConvertible, Equatable, Sendable {
    enum Storage: String { case automatic, leading, trailing, top, bottom }
    let storage: Storage
    public static let automatic = AxisMarkPosition(storage: .automatic)
    public static let leading = AxisMarkPosition(storage: .leading)
    public static let trailing = AxisMarkPosition(storage: .trailing)
    public static let top = AxisMarkPosition(storage: .top)
    public static let bottom = AxisMarkPosition(storage: .bottom)
    public var description: String { storage.rawValue }
}

/// The lines, ticks and labels at some values of an axis (`Charts.AxisMarks`).
public struct AxisMarks<Content: AxisMark>: AxisContent {
    let spec: AxisMarksSpec

    public static func _collect(_ content: Self, into axis: inout _AxisContents) { axis.marks.append(content.spec) }

    public init(preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: AxisMarkValues = .automatic,
                @AxisMarkBuilder content: @escaping (AxisValue) -> Content) {
        spec = AxisMarksSpec(preset: preset, position: position, values: values, content: { value in
            var pieces = _AxisPieces()
            Content._collect(content(value), into: &pieces)
            return pieces.pieces
        })
    }
    public init<Value: Plottable>(preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: [Value],
                                  @AxisMarkBuilder content: @escaping (AxisValue) -> Content) {
        self.init(preset: preset, position: position, values: Self.these(values), content: content)
    }
    public init(preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: AxisMarkValues = .automatic,
                @AxisMarkBuilder content: @escaping () -> Content) {
        self.init(preset: preset, position: position, values: values, content: { (_: AxisValue) in content() })
    }
    public init<Value: Plottable>(preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: [Value],
                                  @AxisMarkBuilder content: @escaping () -> Content) {
        self.init(preset: preset, position: position, values: Self.these(values), content: { (_: AxisValue) in content() })
    }

    private static func these<Value: Plottable>(_ values: [Value]) -> AxisMarkValues { AxisMarkValues(storage: .values(values.map(\.plotValue))) }
}

extension AxisMarks where Content == Never {
    private init(_ spec: AxisMarksSpec) { self.spec = spec }

    public init(preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: AxisMarkValues = .automatic, stroke: StrokeStyle? = nil) {
        self.init(AxisMarksSpec(preset: preset, position: position, values: values, stroke: stroke))
    }
    public init<Value: Plottable>(preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: [Value], stroke: StrokeStyle? = nil) {
        self.init(AxisMarksSpec(preset: preset, position: position, values: Self.these(values), stroke: stroke))
    }
    public init<Format: FormatStyle>(
        format: Format, preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: AxisMarkValues = .automatic,
        stroke: StrokeStyle? = nil
    ) where Format.FormatInput: Plottable, Format.FormatOutput == String {
        self.init(AxisMarksSpec(preset: preset, position: position, values: values, format: { Format.FormatInput.from($0).map(format.format) }, stroke: stroke))
    }
    public init<Value: Plottable, Format: FormatStyle>(
        format: Format, preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: [Value], stroke: StrokeStyle? = nil
    ) where Value == Format.FormatInput, Format.FormatOutput == String {
        self.init(format: format, preset: preset, position: position, values: Self.these(values), stroke: stroke)
    }
}

// MARK: Builders

extension Never: AxisMark, AxisContent {
    public static func _collect(_ mark: Never, into pieces: inout _AxisPieces) {}
    public static func _collect(_ content: Never, into axis: inout _AxisContents) {}
}
extension Optional: AxisMark where Wrapped: AxisMark {
    public static func _collect(_ mark: Self, into pieces: inout _AxisPieces) { if let mark { Wrapped._collect(mark, into: &pieces) } }
}
extension Optional: AxisContent where Wrapped: AxisContent {
    public static func _collect(_ content: Self, into axis: inout _AxisContents) { if let content { Wrapped._collect(content, into: &axis) } }
}
extension BuilderEmpty: AxisMark, AxisContent {
    public static func _collect(_ mark: Self, into pieces: inout _AxisPieces) {}
    public static func _collect(_ content: Self, into axis: inout _AxisContents) {}
}
extension BuilderTuple: AxisMark where repeat each T: AxisMark {
    public static func _collect(_ mark: Self, into pieces: inout _AxisPieces) { repeat (each T)._collect(each mark.elements, into: &pieces) }
}
extension BuilderTuple: AxisContent where repeat each T: AxisContent {
    public static func _collect(_ content: Self, into axis: inout _AxisContents) { repeat (each T)._collect(each content.elements, into: &axis) }
}
extension BuilderConditional: AxisMark where TrueContent: AxisMark, FalseContent: AxisMark {
    public static func _collect(_ mark: Self, into pieces: inout _AxisPieces) {
        switch mark.storage {
        case .first(let first): TrueContent._collect(first, into: &pieces)
        case .second(let second): FalseContent._collect(second, into: &pieces)
        }
    }
}
extension BuilderConditional: AxisContent where TrueContent: AxisContent, FalseContent: AxisContent {
    public static func _collect(_ content: Self, into axis: inout _AxisContents) {
        switch content.storage {
        case .first(let first): TrueContent._collect(first, into: &axis)
        case .second(let second): FalseContent._collect(second, into: &axis)
        }
    }
}

public struct AnyAxisMark: AxisMark {
    let storage: any AxisMark
    public init(_ content: any AxisMark) { storage = content }
    public init(erasing content: some AxisMark) { storage = content }
    public static func _collect(_ mark: Self, into pieces: inout _AxisPieces) {
        func open<M: AxisMark>(_ mark: M) { M._collect(mark, into: &pieces) }
        open(mark.storage)
    }
}

public struct AnyAxisContent: AxisContent {
    let storage: any AxisContent
    public init(_ content: any AxisContent) { storage = content }
    public init(erasing content: some AxisContent) { storage = content }
    public static func _collect(_ content: Self, into axis: inout _AxisContents) {
        func open<C: AxisContent>(_ content: C) { C._collect(content, into: &axis) }
        open(content.storage)
    }
}

@resultBuilder public struct AxisMarkBuilder {
    public static func buildExpression<Content: AxisMark>(_ content: Content) -> Content { content }
    public static func buildBlock() -> BuilderEmpty { BuilderEmpty() }
    public static func buildBlock<Content: AxisMark>(_ content: Content) -> Content { content }
    @_disfavoredOverload
    public static func buildBlock<each Content: AxisMark>(_ content: repeat each Content) -> BuilderTuple<repeat each Content> {
        BuilderTuple(repeat each content)
    }
    public static func buildIf<Content: AxisMark>(_ content: Content?) -> Content? { content }
    public static func buildEither<First: AxisMark, Second: AxisMark>(first: First) -> BuilderConditional<First, Second> { .init(storage: .first(first)) }
    public static func buildEither<First: AxisMark, Second: AxisMark>(second: Second) -> BuilderConditional<First, Second> { .init(storage: .second(second)) }
    public static func buildLimitedAvailability(_ content: some AxisMark) -> AnyAxisMark { AnyAxisMark(content) }
}

@resultBuilder public struct AxisContentBuilder {
    public static func buildExpression<Content: AxisContent>(_ content: Content) -> Content { content }
    public static func buildBlock() -> BuilderEmpty { BuilderEmpty() }
    public static func buildBlock<Content: AxisContent>(_ content: Content) -> Content { content }
    @_disfavoredOverload
    public static func buildBlock<each Content: AxisContent>(_ content: repeat each Content) -> BuilderTuple<repeat each Content> {
        BuilderTuple(repeat each content)
    }
    public static func buildIf<Content: AxisContent>(_ content: Content?) -> Content? { content }
    public static func buildEither<First: AxisContent, Second: AxisContent>(first: First) -> BuilderConditional<First, Second> { .init(storage: .first(first)) }
    public static func buildEither<First: AxisContent, Second: AxisContent>(second: Second) -> BuilderConditional<First, Second> { .init(storage: .second(second)) }
    public static func buildLimitedAvailability(_ content: some AxisContent) -> AnyAxisContent { AnyAxisContent(content) }
}
