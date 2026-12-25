import AtomicUI
import Foundation
import Testing
@testable import AtomicChart

/// The numbers were taken from Swift Charts on macOS 15.
@MainActor struct ChartTests {
    /// Texts are 7 points wide for each letter.
    private func layout(_ options: ChartOptions = ChartOptions(), size: CGSize = CGSize(width: 340, height: 200), @ChartContentBuilder _ content: () -> some ChartContent) -> ChartLayout {
        func collect<C: ChartContent>(_ content: C) -> [Mark] {
            var marks = _ChartMarks()
            C._collect(content, into: &marks)
            return marks.items
        }
        return ChartLayout(collect(content()), options: options, size: size, locale: Locale(identifier: "en_US")) { _ in CGSize(width: 14, height: 14) }
    }

    @Test(arguments: [
        (0.0, 55.0, 0.0, 60.0, 20.0), (0, 65, 0, 75, 25), (0, 11, 0, 15, 5), (0, 6, 0, 6, 2), (-1, 1, -1, 1, 0.5), (0, 135795, 0, 150000, 50000),
    ])
    func numberTicks(low: Double, high: Double, start: Double, end: Double, step: Double) {
        let ticks = NumberTicks(low: low, high: high)
        #expect(ticks.low == start && ticks.high == end && ticks.step == step)
    }

    @Test func wholeNumbersHaveNoTicksBetweenThem() {
        #expect(NumberTicks(low: 0, high: 2, minimumStep: 1).step == 1)
    }

    @Test func daysHaveTheirTicksAtMidnight() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 1)))
        let end = start.addingTimeInterval(5 * 86400)
        let ticks = DateTicks.best(for: start...end, calendar: calendar)
        #expect(ticks.unit == .day)
        #expect(ticks.dates(in: start...end, calendar: calendar).allSatisfy { calendar.startOfDay(for: $0) == $0 })
    }

    @Test func theAxesTakeRoomFromThePlot() {
        let layout = layout { BarMark(x: .value("Month", "Jan"), y: .value("Units", 55)) }
        #expect(layout.plot == CGRect(x: 0, y: 0, width: 322, height: 182))
    }

    @Test func hiddenAxesLeaveAllOfItAndTheDomainAsItIs() {
        var options = ChartOptions()
        (options.x.visibility, options.y.visibility) = (.hidden, .hidden)
        let layout = layout(options) { BarMark(x: .value("Month", "Jan"), y: .value("Units", 55)) }
        #expect(layout.plot.size == CGSize(width: 340, height: 200))
        #expect(layout.y.range == 0...55)
    }

    @Test func barsAtTheSamePlaceStackAndNegativeOnesGoDown() {
        let layout = layout {
            ForEach([30, 20, -10, -5].indices, id: \.self) { BarMark(x: .value("Month", "Jan"), y: .value("Units", [30, 20, -10, -5][$0])) }
        }
        let ends = layout.marks.map { $0.mark.y.data.map { $0.value.amount } }
        #expect(ends == [[0, 30], [30, 50], [0, -10], [-10, -15]])
        #expect(layout.marks.map(\.roundsEnd) == [false, true, false, true])
    }

    @Test func normalizedBarsGoToOneHundred() {
        let layout = layout {
            BarMark(x: .value("Month", "Jan"), y: .value("Units", 30), stacking: .normalized)
            BarMark(x: .value("Month", "Jan"), y: .value("Units", 10), stacking: .normalized)
        }
        #expect(layout.marks.map { $0.mark.y.data.map { $0.value.amount } } == [[0, 75], [75, 100]])
        #expect(layout.y.range == 0...100)
    }

    @Test func aBarTakesSevenTenthsOfItsBand() throws {
        let layout = layout {
            BarMark(x: .value("Month", "Jan"), y: .value("Units", 60))
            BarMark(x: .value("Month", "Feb"), y: .value("Units", 30))
        }
        let rect = try #require(layout.rect(of: layout.marks[1]))
        #expect(abs(rect.width - 161 * 0.7) < 0.01 && abs(rect.midX - 241.5) < 0.01)
        #expect(rect.maxY == 182 && rect.minY == 91)
    }

    @Test func groupedBarsAreBesideEachOther() throws {
        let layout = layout {
            BarMark(x: .value("Month", "Jan"), y: .value("Units", 60)).position(by: .value("Region", "North"))
            BarMark(x: .value("Month", "Jan"), y: .value("Units", 30)).position(by: .value("Region", "South"))
        }
        let first = try #require(layout.rect(of: layout.marks[0])), second = try #require(layout.rect(of: layout.marks[1]))
        #expect(first.maxX < second.minX && first.maxY == second.maxY)
    }

    @Test func aProxyGoesToPlacesAndBack() throws {
        let proxy = ChartProxy(layout: layout {
            PointMark(x: .value("X", 6.0), y: .value("Kind", "b"))
            PointMark(x: .value("X", 1.0), y: .value("Kind", "a"))
        })
        let place = try #require(proxy.position(forX: 3.0))
        #expect(proxy.value(atX: place, as: Double.self) == 3)
        #expect(proxy.value(atY: 5, as: String.self) == "b")
        #expect(proxy.position(forY: "c") == nil && proxy.value(atX: 5, as: String.self) == nil)
        #expect(proxy.yDomain(dataType: String.self) == ["b", "a"])
    }

    @Test func slicesGoOneAfterAnother() {
        let layout = layout {
            SectorMark(angle: .value("A", 1))
            SectorMark(angle: .value("A", 3))
        }
        #expect(layout.marks.compactMap(\.slice) == [0...0.25, 0.25...1])
        #expect(layout.value(atPart: 0.5) == .number(2))
        #expect(layout.plot.size == CGSize(width: 340, height: 200))
    }

    @Test func eachSeriesHasItsPlaceInTheLegend() {
        let layout = layout {
            BarMark(x: .value("Month", "Jan"), y: .value("Units", 60)).foregroundStyle(by: .value("Region", "North"))
            BarMark(x: .value("Month", "Feb"), y: .value("Units", 60)).foregroundStyle(by: .value("Region", "South"))
            BarMark(x: .value("Month", "Mar"), y: .value("Units", 60)).foregroundStyle(by: .value("Region", "North"))
        }
        #expect(layout.legend?.items.map(\.name) == ["North", "South"])
    }

    @Test func aLogarithmicScaleHasPowersOfTen() throws {
        var options = ChartOptions()
        options.y.scale.type = .log
        let layout = layout(options) {
            PointMark(x: .value("X", 1), y: .value("Y", 20))
            PointMark(x: .value("X", 2), y: .value("Y", 5000))
        }
        #expect(layout.y.range == 10...10000)
        #expect(abs(try #require(layout.y.position(.number(100))) - layout.plot.height * 2 / 3) < 0.001)
    }

    @Test func textsInConditionsAreMeasuredAsTexts() {
        let value: Int? = 3
        @ViewBuilder var label: some View { if let value { Text("\(value)") } }
        #expect(text(in: label) != nil)
        #expect(text(in: Text("a").padding()) == nil)
    }
}
