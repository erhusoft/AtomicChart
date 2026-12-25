import AtomicUI
import Foundation

/// A value as the scales see it.
enum PlotValue: Hashable, Sendable {
    case number(Double)
    case date(Date)
    case category(String)

    /// Where it is among the values of its kind; categories have no place of their own.
    var amount: Double? {
        switch self {
        case .number(let number): number
        case .date(let date): date.timeIntervalSinceReferenceDate
        case .category: nil
        }
    }
}

/// A type whose values a chart can place (`Charts.Plottable`).
public protocol Plottable {
    associatedtype PrimitivePlottable: PrimitivePlottableProtocol
    /// The value the chart places.
    var primitivePlottable: PrimitivePlottable { get }
    /// The value of this type for one of the chart, when there is one.
    init?(primitivePlottable: PrimitivePlottable)
}

/// The types a chart places by itself (`Charts.PrimitivePlottableProtocol`).
public protocol PrimitivePlottableProtocol: Plottable where Self == PrimitivePlottable {
    static var _primitivePlottableKind: _PrimitivePlottableKind<Self> { get }
}

extension PrimitivePlottableProtocol {
    public var primitivePlottable: Self { self }
    public init?(primitivePlottable: Self) { self = primitivePlottable }
}

/// How a primitive type goes to the scales and comes back from them.
public struct _PrimitivePlottableKind<Value: PrimitivePlottableProtocol> {
    let encode: (Value) -> PlotValue
    let decode: (PlotValue) -> Value?
    var isInteger = false
}

extension Plottable where Self: RawRepresentable, RawValue == String {
    public var primitivePlottable: String { rawValue }
    public init?(primitivePlottable: String) { self.init(rawValue: primitivePlottable) }
}

extension Plottable {
    static var isInteger: Bool { PrimitivePlottable._primitivePlottableKind.isInteger }
    var plotValue: PlotValue { PrimitivePlottable._primitivePlottableKind.encode(primitivePlottable) }

    static func from(_ value: PlotValue) -> Self? {
        PrimitivePlottable._primitivePlottableKind.decode(value).flatMap(Self.init(primitivePlottable:))
    }
}

extension BinaryInteger where Self: PrimitivePlottableProtocol {
    static var integerKind: _PrimitivePlottableKind<Self> {
        _PrimitivePlottableKind(encode: { .number(Double($0)) }, decode: {
            guard case .number(let number) = $0, number.isFinite else { return nil }
            return Self(exactly: number.rounded())
        }, isInteger: true)
    }
}

extension BinaryFloatingPoint where Self: PrimitivePlottableProtocol {
    static var floatingKind: _PrimitivePlottableKind<Self> {
        _PrimitivePlottableKind(encode: { .number(Double($0)) }, decode: {
            if case .number(let number) = $0 { Self(number) } else { nil }
        })
    }
}

extension Double: Plottable, PrimitivePlottableProtocol {
    public static var _primitivePlottableKind: _PrimitivePlottableKind<Double> { floatingKind }
}
extension Float: Plottable, PrimitivePlottableProtocol {
    public static var _primitivePlottableKind: _PrimitivePlottableKind<Float> { floatingKind }
}
extension Int: Plottable, PrimitivePlottableProtocol {
    public static var _primitivePlottableKind: _PrimitivePlottableKind<Int> { integerKind }
}
extension Int8: Plottable, PrimitivePlottableProtocol {
    public static var _primitivePlottableKind: _PrimitivePlottableKind<Int8> { integerKind }
}
extension Int16: Plottable, PrimitivePlottableProtocol {
    public static var _primitivePlottableKind: _PrimitivePlottableKind<Int16> { integerKind }
}
extension Int32: Plottable, PrimitivePlottableProtocol {
    public static var _primitivePlottableKind: _PrimitivePlottableKind<Int32> { integerKind }
}
extension Int64: Plottable, PrimitivePlottableProtocol {
    public static var _primitivePlottableKind: _PrimitivePlottableKind<Int64> { integerKind }
}
extension UInt: Plottable, PrimitivePlottableProtocol {
    public static var _primitivePlottableKind: _PrimitivePlottableKind<UInt> { integerKind }
}
extension UInt8: Plottable, PrimitivePlottableProtocol {
    public static var _primitivePlottableKind: _PrimitivePlottableKind<UInt8> { integerKind }
}
extension UInt16: Plottable, PrimitivePlottableProtocol {
    public static var _primitivePlottableKind: _PrimitivePlottableKind<UInt16> { integerKind }
}
extension UInt32: Plottable, PrimitivePlottableProtocol {
    public static var _primitivePlottableKind: _PrimitivePlottableKind<UInt32> { integerKind }
}
extension UInt64: Plottable, PrimitivePlottableProtocol {
    public static var _primitivePlottableKind: _PrimitivePlottableKind<UInt64> { integerKind }
}
extension Decimal: Plottable {
    public var primitivePlottable: Double { NSDecimalNumber(decimal: self).doubleValue }
    public init?(primitivePlottable: Double) { self.init(primitivePlottable) }
}
extension String: Plottable, PrimitivePlottableProtocol {
    public static var _primitivePlottableKind: _PrimitivePlottableKind<String> {
        _PrimitivePlottableKind(encode: { .category($0) }, decode: { if case .category(let name) = $0 { name } else { nil } })
    }
}
extension Date: Plottable, PrimitivePlottableProtocol {
    public static var _primitivePlottableKind: _PrimitivePlottableKind<Date> {
        _PrimitivePlottableKind(encode: { .date($0) }, decode: { if case .date(let date) = $0 { date } else { nil } })
    }
}

/// A value, or all from one to another, of what a mark shows.
struct Datum {
    var value: PlotValue
    /// Where it ends, when it takes up a part of the axis: a range of numbers or a unit of the calendar.
    var end: PlotValue?
    var isInteger = false
    /// The unit of the calendar it takes up.
    var unit: Calendar.Component?
}

/// A value with the name of what it is (`Charts.PlottableValue`).
public struct PlottableValue<Value: Plottable> {
    var label: Text
    var datum: Datum

    public static func value(_ label: Text, _ value: Value) -> PlottableValue<Value> {
        PlottableValue(label: label, datum: Datum(value: value.plotValue, isInteger: Value.isInteger))
    }

    public static func value(_ labelKey: LocalizedStringKey, _ value: Value) -> PlottableValue<Value> { .value(Text(labelKey), value) }

    @_disfavoredOverload
    public static func value<S: StringProtocol>(_ label: S, _ value: Value) -> PlottableValue<Value> { .value(Text(label), value) }
}

extension PlottableValue where Value: Comparable {
    public static func value(_ label: Text, _ range: Range<Value>) -> PlottableValue<Value> {
        PlottableValue(label: label, datum: Datum(value: range.lowerBound.plotValue, end: range.upperBound.plotValue, isInteger: Value.isInteger))
    }

    public static func value(_ labelKey: LocalizedStringKey, _ range: Range<Value>) -> PlottableValue<Value> { .value(Text(labelKey), range) }

    @_disfavoredOverload
    public static func value<S: StringProtocol>(_ label: S, _ range: Range<Value>) -> PlottableValue<Value> { .value(Text(label), range) }

    public static func value(_ label: Text, _ range: ChartBinRange<Value>) -> PlottableValue<Value> {
        .value(label, range.lowerBound..<range.upperBound)
    }

    public static func value(_ labelKey: LocalizedStringKey, _ range: ChartBinRange<Value>) -> PlottableValue<Value> { .value(Text(labelKey), range) }

    @_disfavoredOverload
    public static func value<S: StringProtocol>(_ label: S, _ range: ChartBinRange<Value>) -> PlottableValue<Value> { .value(Text(label), range) }
}

extension PlottableValue where Value == Date {
    /// The whole unit of the calendar `date` is in.
    public static func value(_ label: Text, _ date: Date, unit: Calendar.Component, calendar: Calendar? = nil) -> PlottableValue<Value> {
        guard let interval = (calendar ?? .current).dateInterval(of: unit, for: date) else { return .value(label, date) }
        return PlottableValue(label: label, datum: Datum(value: .date(interval.start), end: .date(interval.end), unit: unit))
    }

    public static func value(_ labelKey: LocalizedStringKey, _ date: Date, unit: Calendar.Component, calendar: Calendar? = nil) -> PlottableValue<Value> {
        .value(Text(labelKey), date, unit: unit, calendar: calendar)
    }

    @_disfavoredOverload
    public static func value<S: StringProtocol>(_ label: S, _ date: Date, unit: Calendar.Component, calendar: Calendar? = nil) -> PlottableValue<Value> {
        .value(Text(label), date, unit: unit, calendar: calendar)
    }
}
