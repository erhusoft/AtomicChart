import Foundation

/// The values an axis marks by itself over a range of numbers.
///
/// Among the round steps, the one whose number of marks is nearest to the wanted one; then the one that takes the domain
/// the least further, and then the smallest [O: 110 ranges of Swift Charts].
struct NumberTicks {
    var step: Double
    var low: Double
    var high: Double

    static let automaticCount = 4

    init(low: Double, high: Double, desiredCount: Int = automaticCount, minimumStep: Double = 0) {
        let high = high > low ? high : low + 1
        let size = floor(log10((high - low) / Double(max(desiredCount, 1))))
        var best: (distance: Int, length: Double, step: Double)?
        for exponent in stride(from: size - 1, through: size + 2, by: 1) {
            // A quarter of ten has a decimal more than the others.
            for digit in exponent >= 1 ? [1, 2, 2.5, 5] : [1.0, 2, 5] {
                let step = exponent < 0 ? digit / pow(10, -exponent) : digit * pow(10, exponent)
                guard step >= minimumStep * (1 - 1e-9) else { continue }
                let (first, last) = Self.bounds(low, high, step)
                let count = Int(last - first) + 1
                let candidate = (distance: abs(count - desiredCount), length: (last - first) * step, step: step)
                let isBetter = best.map {
                    candidate.distance != $0.distance ? candidate.distance < $0.distance
                        : candidate.length < $0.length - step * 1e-9
                } ?? true
                if isBetter { best = candidate }
            }
        }
        step = best?.step ?? max(minimumStep, high - low)
        let (first, last) = Self.bounds(low, high, step)
        (self.low, self.high) = (first * step, last * step)
    }

    init(low: Double, high: Double, step: Double) {
        self.step = step
        let (first, last) = Self.bounds(low, high, step)
        (self.low, self.high) = (first * step, last * step)
    }

    /// The multiples of `step` around a range.
    private static func bounds(_ low: Double, _ high: Double, _ step: Double) -> (Double, Double) {
        ((low / step + 1e-9).rounded(.down), (high / step - 1e-9).rounded(.up))
    }

    /// The marks from `low` to `high`.
    func values(in range: ClosedRange<Double>) -> [Double] {
        let first = (range.lowerBound / step - 1e-9).rounded(.up), last = (range.upperBound / step + 1e-9).rounded(.down)
        guard step > 0, last >= first, last - first < 10_000 else { return [] }
        // In whole numbers, so that nothing adds up.
        return stride(from: first, through: last, by: 1).map { step < 1 ? $0 / (1 / step).rounded(.toNearestOrEven, ifNear: 1 / step) : $0 * step }
    }

    /// How many decimals tell the marks apart.
    var decimals: Int { step >= 1 ? 0 : max(0, Int(-floor(log10(step) + 1e-9))) }
}

extension Double {
    fileprivate func rounded(_ rule: FloatingPointRoundingRule, ifNear value: Double) -> Double {
        let whole = rounded(rule)
        return abs(whole - value) < 1e-6 ? whole : value
    }
}

/// The dates an axis marks: every `count` of a unit of the calendar.
struct DateTicks: Equatable {
    var unit: Calendar.Component
    var count: Int

    private static let steps: [(DateTicks, seconds: Double)] = [
        (.init(unit: .second, count: 1), 1), (.init(unit: .second, count: 5), 5), (.init(unit: .second, count: 15), 15),
        (.init(unit: .second, count: 30), 30), (.init(unit: .minute, count: 1), 60), (.init(unit: .minute, count: 5), 300),
        (.init(unit: .minute, count: 15), 900), (.init(unit: .minute, count: 30), 1800), (.init(unit: .hour, count: 1), 3600),
        (.init(unit: .hour, count: 3), 10800), (.init(unit: .hour, count: 6), 21600), (.init(unit: .hour, count: 12), 43200),
        (.init(unit: .day, count: 1), 86400), (.init(unit: .day, count: 2), 172_800), (.init(unit: .weekOfYear, count: 1), 604_800),
        (.init(unit: .weekOfYear, count: 2), 1_209_600), (.init(unit: .month, count: 1), 2_629_800),
        (.init(unit: .month, count: 2), 5_259_600), (.init(unit: .month, count: 3), 7_889_400), (.init(unit: .month, count: 6), 15_778_800),
    ] + [1, 2, 5, 10, 20, 50, 100, 200, 500, 1000].map { (.init(unit: .year, count: $0), 31_557_600 * Double($0)) }

    /// The step whose marks are nearest to `desiredCount` [O: 21 ranges of Swift Charts].
    static func best(for range: ClosedRange<Date>, desiredCount: Int = NumberTicks.automaticCount, calendar: Calendar) -> DateTicks {
        let length = range.upperBound.timeIntervalSince(range.lowerBound)
        var best: (ticks: DateTicks, distance: Int)?
        for (ticks, seconds) in steps where length / seconds < 400 {
            let distance = abs(ticks.dates(in: range, calendar: calendar).count - desiredCount)
            if distance < best?.distance ?? .max { best = (ticks, distance) }
        }
        return best?.ticks ?? DateTicks(unit: .year, count: 1000)
    }

    /// Every date from the start of the unit `start` is in, until after `end`.
    private func dates(from start: Date, to end: Date, calendar: Calendar) -> [Date] {
        guard var date = calendar.dateInterval(of: unit, for: start)?.start, count > 0 else { return [] }
        if unit != .year, unit != .month, unit != .weekOfYear, unit != .day {
            // Within the larger unit: at the hours 0, 6, 12…, and not from the one it starts at.
            let larger: Calendar.Component = unit == .hour ? .day : unit == .minute ? .hour : .minute
            if let origin = calendar.dateInterval(of: larger, for: start)?.start {
                let value = calendar.dateComponents([unit], from: origin, to: date).value(for: unit) ?? 0
                date = calendar.date(byAdding: unit, value: -(value % count), to: date) ?? date
            }
        }
        var dates: [Date] = [date], index = 1
        while let last = dates.last, last < end, index < 10_000,
              let next = calendar.date(byAdding: unit, value: index * count, to: date) {
            dates.append(next)
            index += 1
        }
        return dates
    }

    func dates(in range: ClosedRange<Date>, calendar: Calendar) -> [Date] {
        dates(from: range.lowerBound, to: range.upperBound, calendar: calendar).filter { range.contains($0) }
    }

    /// The dates with the ones before and after the range.
    func dates(covering range: ClosedRange<Date>, calendar: Calendar) -> [Date] {
        let dates = dates(from: range.lowerBound, to: range.upperBound, calendar: calendar)
        return dates.count > 1 ? dates : dates + [calendar.date(byAdding: unit, value: count, to: range.lowerBound) ?? range.upperBound]
    }

    /// How a date is written when the axis marks these [O].
    func text(_ date: Date, locale: Locale) -> String {
        let style = Date.FormatStyle(locale: locale)
        return switch unit {
        case .second: date.formatted(style.hour().minute().second())
        case .minute: date.formatted(style.hour().minute())
        case .hour: date.formatted(style.hour())
        case .day, .weekOfYear: date.formatted(style.month(.abbreviated).day())
        case .month: date.formatted(style.month(.abbreviated))
        default: date.formatted(style.year())
        }
    }
}
