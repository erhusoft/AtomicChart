@_spi(Host) import AtomicCore
import AtomicUI
import Foundation

/// What a chart draws (`Charts.ChartContent`): marks, or a group of them.
@MainActor @preconcurrency public protocol ChartContent {
    associatedtype Body: ChartContent
    @ChartContentBuilder var body: Body { get }
    /// Adds its marks to the ones of the chart.
    static func _collect(_ content: Self, into marks: inout _ChartMarks)
}

extension ChartContent {
    public static func _collect(_ content: Self, into marks: inout _ChartMarks) { Body._collect(content.body, into: &marks) }
}

/// A piece of a chart that is made of others or is drawn by the chart itself.
@MainActor @preconcurrency protocol PrimitiveChartContent: ChartContent where Body == Never {}

extension PrimitiveChartContent {
    public var body: Never { fatalError("\(Self.self) has no body") }
}

/// The marks of a chart, in the order they are drawn.
public struct _ChartMarks {
    var items: [Mark] = []
}

extension Never: ChartContent {
    @_implements(ChartContent, body) public var _chartBody: Never { fatalError("Never has no body") }
    public static func _collect(_ content: Never, into marks: inout _ChartMarks) {}
}

extension Optional: ChartContent where Wrapped: ChartContent {
    public typealias Body = Never
    public var body: Never { fatalError("Optional has no body") }
    public static func _collect(_ content: Self, into marks: inout _ChartMarks) {
        if let content { Wrapped._collect(content, into: &marks) }
    }
}

extension ForEach: ChartContent where Content: ChartContent {
    public typealias Body = Never
    public var body: Never { fatalError("ForEach has no body") }
    public static func _collect(_ content: Self, into marks: inout _ChartMarks) {
        for element in content.data { Content._collect(content.content(element), into: &marks) }
    }

    public init(_ data: Data, id: KeyPath<Data.Element, ID>, @ChartContentBuilder content: @escaping (Data.Element) -> Content) {
        self.init(_data: data, id: id, content: content)
    }
}

extension ForEach where ID == Data.Element.ID, Content: ChartContent, Data.Element: Identifiable {
    public init(_ data: Data, @ChartContentBuilder content: @escaping (Data.Element) -> Content) {
        self.init(_data: data, id: \.id, content: content)
    }
}

extension ForEach where Data == Range<Int>, ID == Int, Content: ChartContent {
    public init(_ data: Range<Int>, @ChartContentBuilder content: @escaping (Int) -> Content) {
        self.init(_data: data, id: \.self, content: content)
    }
}

// MARK: Builders

/// Nothing (`Charts.BuilderEmpty`).
public struct BuilderEmpty: Sendable {
    public init() {}
}

/// Several pieces, one after another.
public struct BuilderTuple<each T> {
    var elements: (repeat each T)
    init(_ elements: repeat each T) { self.elements = (repeat each elements) }
}

/// One of two pieces (`Charts.BuilderConditional`).
public struct BuilderConditional<TrueContent, FalseContent> {
    enum Storage { case first(TrueContent), second(FalseContent) }
    var storage: Storage
}

extension BuilderEmpty: ChartContent {
    public var body: Never { fatalError("BuilderEmpty has no body") }
    public static func _collect(_ content: Self, into marks: inout _ChartMarks) {}
}

extension BuilderTuple: ChartContent where repeat each T: ChartContent {
    public typealias Body = Never
    public var body: Never { fatalError("BuilderTuple has no body") }
    public static func _collect(_ content: Self, into marks: inout _ChartMarks) {
        repeat (each T)._collect(each content.elements, into: &marks)
    }
}

extension BuilderConditional: ChartContent where TrueContent: ChartContent, FalseContent: ChartContent {
    public typealias Body = Never
    public var body: Never { fatalError("BuilderConditional has no body") }
    public static func _collect(_ content: Self, into marks: inout _ChartMarks) {
        switch content.storage {
        case .first(let first): TrueContent._collect(first, into: &marks)
        case .second(let second): FalseContent._collect(second, into: &marks)
        }
    }
}

/// Any content of a chart (`Charts.AnyChartContent`).
public struct AnyChartContent: PrimitiveChartContent {
    let storage: any ChartContent
    public init(_ content: any ChartContent) { storage = content }
    public init(erasing content: some ChartContent) { storage = content }
    public static func _collect(_ content: Self, into marks: inout _ChartMarks) {
        func open<C: ChartContent>(_ content: C) { C._collect(content, into: &marks) }
        open(content.storage)
    }
}

@resultBuilder public struct ChartContentBuilder {
    public static func buildExpression<Content: ChartContent>(_ content: Content) -> Content { content }
    public static func buildBlock() -> BuilderEmpty { BuilderEmpty() }
    public static func buildBlock<Content: ChartContent>(_ content: Content) -> Content { content }
    @_disfavoredOverload
    public static func buildBlock<each Content: ChartContent>(_ content: repeat each Content) -> BuilderTuple<repeat each Content> {
        BuilderTuple(repeat each content)
    }
    public static func buildIf<Content: ChartContent>(_ content: Content?) -> Content? { content }
    public static func buildEither<First: ChartContent, Second: ChartContent>(first: First) -> BuilderConditional<First, Second> {
        BuilderConditional(storage: .first(first))
    }
    public static func buildEither<First: ChartContent, Second: ChartContent>(second: Second) -> BuilderConditional<First, Second> {
        BuilderConditional(storage: .second(second))
    }
    public static func buildLimitedAvailability(_ content: some ChartContent) -> AnyChartContent { AnyChartContent(content) }
}

/// Several marks as one piece (`Charts.Plot`).
public struct Plot<Content: ChartContent>: PrimitiveChartContent {
    let content: Content
    public init(@ChartContentBuilder content: () -> Content) { self.content = content() }
    public static func _collect(_ content: Self, into marks: inout _ChartMarks) { Content._collect(content.content, into: &marks) }
}
