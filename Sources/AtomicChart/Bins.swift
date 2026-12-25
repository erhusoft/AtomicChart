import AtomicUI
import Foundation

/// One of the parts bins make of a range (`Charts.ChartBinRange`).
public struct ChartBinRange<Bound: Comparable>: RangeExpression {
    public let lowerBound: Bound
    public let upperBound: Bound
    /// The last bin has its upper bound too.
    var isClosed = false

    public func contains(_ element: Bound) -> Bool {
        element >= lowerBound && (element < upperBound || isClosed && element == upperBound)
    }

    public func relative<C: Collection>(to collection: C) -> Range<Bound> where Bound == C.Index {
        lowerBound..<(isClosed && upperBound < collection.endIndex ? collection.index(after: upperBound) : upperBound)
    }
}

/// The bin of `value` among the ones `thresholds` separate.
private func bin<Value: Comparable>(of value: Value, in thresholds: [Value]) -> Int {
    let next = thresholds.firstIndex { $0 > value } ?? thresholds.count
    return Swift.min(Swift.max(next - 1, 0), Swift.max(thresholds.count - 2, 0))
}

/// Parts of the same size of a range of numbers (`Charts.NumberBins`).
public struct NumberBins<Value: Comparable & Numeric>: Collection, Equatable {
    public let thresholds: [Value]

    public init(thresholds: [Value]) { self.thresholds = thresholds }

    public init(size: Value, range: ClosedRange<Value>) where Value: BinaryFloatingPoint {
        self.init(from: Double(range.lowerBound), to: Double(range.upperBound), step: Double(size)) { Value($0) }
    }

    public init(size: Value, range: ClosedRange<Value>) where Value: BinaryInteger {
        self.init(from: Double(range.lowerBound), to: Double(range.upperBound), step: Double(size)) { Value($0) }
    }

    public init(range: ClosedRange<Value>, count: Int) where Value: BinaryFloatingPoint {
        let size = (range.upperBound - range.lowerBound) / Value(Swift.max(count, 1))
        self.init(thresholds: (0...Swift.max(count, 1)).map { range.lowerBound + Value($0) * size })
    }

    public init(range: ClosedRange<Value>, count: Int) where Value: BinaryInteger {
        let size = Swift.max(1, (Double(range.upperBound - range.lowerBound) / Double(Swift.max(count, 1))).rounded(.up))
        self.init(thresholds: (0...Swift.max(count, 1)).map { range.lowerBound + Value(Double($0) * size) })
    }

    public init(range: ClosedRange<Value>, desiredCount: Int = 10, minimumStride: Value = 0) where Value: BinaryFloatingPoint {
        self.init(Double(range.lowerBound), Double(range.upperBound), desiredCount, minimum: Double(minimumStride)) { Value($0) }
    }

    public init(range: ClosedRange<Value>, desiredCount: Int = 10, minimumStride: Value = 0) where Value: BinaryInteger {
        self.init(Double(range.lowerBound), Double(range.upperBound), desiredCount, minimum: Swift.max(1, Double(minimumStride))) { Value($0) }
    }

    public init(data: [Value], desiredCount: Int? = nil, minimumStride: Value = 0) where Value: BinaryFloatingPoint {
        self.init(range: (data.min() ?? 0)...(data.max() ?? 1), desiredCount: desiredCount ?? Self.count(for: data.count), minimumStride: minimumStride)
    }

    public init(data: [Value], desiredCount: Int? = nil, minimumStride: Value = 0) where Value: BinaryInteger {
        self.init(range: (data.min() ?? 0)...(data.max() ?? 1), desiredCount: desiredCount ?? Self.count(for: data.count), minimumStride: minimumStride)
    }

    /// Sturges' rule.
    private static func count(for values: Int) -> Int { Int(log2(Double(Swift.max(values, 1))).rounded(.up)) + 1 }

    private init(_ low: Double, _ high: Double, _ desiredCount: Int, minimum: Double, _ value: (Double) -> Value) {
        let steps = NumberTicks(low: low, high: high, desiredCount: desiredCount + 1, minimumStep: minimum)
        self.init(from: low, to: high, step: steps.step, value)
    }

    private init(from low: Double, to high: Double, step: Double, _ value: (Double) -> Value) {
        guard step > 0 else { self.init(thresholds: [value(low), value(high)]); return }
        let first = (low / step).rounded(.down), last = Swift.max((high / step).rounded(.up), first + 1)
        self.init(thresholds: stride(from: first, through: last, by: 1).map { value($0 * step) })
    }

    public subscript(position: Int) -> ChartBinRange<Value> {
        ChartBinRange(lowerBound: thresholds[position], upperBound: thresholds[position + 1], isClosed: position == endIndex - 1)
    }

    /// The bin `value` is in, or the nearest one.
    public func index(for value: Value) -> Int { bin(of: value, in: thresholds) }
    public func index(after i: Int) -> Int { i + 1 }
    public var startIndex: Int { 0 }
    public var endIndex: Int { Swift.max(thresholds.count - 1, 0) }
}

/// Parts of a range of dates (`Charts.DateBins`).
public struct DateBins: Collection, Equatable {
    public let thresholds: [Date]

    public init(thresholds: [Date]) { self.thresholds = thresholds }

    public init(timeInterval: TimeInterval, range: ClosedRange<Date>) {
        var dates = [range.lowerBound]
        while timeInterval > 0, let last = dates.last, last < range.upperBound { dates.append(last.addingTimeInterval(timeInterval)) }
        self.init(thresholds: dates)
    }

    public init(unit: Calendar.Component, by stride: Int = 1, range: ClosedRange<Date>, calendar: Calendar = .autoupdatingCurrent) {
        self.init(thresholds: DateTicks(unit: unit, count: stride).dates(covering: range, calendar: calendar))
    }

    public init(range: ClosedRange<Date>, desiredCount: Int = 10, calendar: Calendar = .autoupdatingCurrent) {
        let ticks = DateTicks.best(for: range, desiredCount: desiredCount + 1, calendar: calendar)
        self.init(thresholds: ticks.dates(covering: range, calendar: calendar))
    }

    public init(data: [Date], desiredCount: Int? = nil, calendar: Calendar = .autoupdatingCurrent) {
        let low = data.min() ?? .now, high = data.max() ?? .now
        self.init(range: low...high, desiredCount: desiredCount ?? Int(log2(Double(Swift.max(data.count, 1))).rounded(.up)) + 1, calendar: calendar)
    }

    public subscript(position: Int) -> ChartBinRange<Date> {
        ChartBinRange(lowerBound: thresholds[position], upperBound: thresholds[position + 1], isClosed: position == endIndex - 1)
    }

    /// The bin `value` is in, or the nearest one.
    public func index(for value: Date) -> Int { bin(of: value, in: thresholds) }
    public func index(after i: Int) -> Int { i + 1 }
    public var startIndex: Int { 0 }
    public var endIndex: Int { Swift.max(thresholds.count - 1, 0) }
}
