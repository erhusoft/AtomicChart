import AtomicUI
import Foundation

/// The names of the values that chose styles and symbols, or the colors of the numbers.
struct Legend {
    struct Item {
        var name: String
        var style: AnyShapeStyle
        var symbol: AnyChartSymbolShape
        var line: StrokeStyle?
        var origin = CGPoint.zero
    }

    static let symbolWidth = 8.0, symbolGap = 5.0, itemGap = 8.0, gradientWidth = 120.0

    var items: [Item] = []
    /// The numbers under the colors, and where they go along them.
    var numbers: [(text: String, part: Double)] = []
    var colors: [Color] = []
    var view: AnyView?
    var size = CGSize.zero
    var origin = CGPoint.zero

    init?(_ layout: ChartLayout) {
        let options = layout.options
        guard options.legend.visibility != .hidden else { return nil }
        if let view = options.legend.view {
            self.view = view
            size = layout.sizes["legend"] ?? CGSize(width: 0, height: ChartLayout.textHeight)
            return
        }
        let styled = options.styles.domain ?? layout.styleValues
        if let first = styled.first, !layout.styleValues.isEmpty, first.amount != nil {
            let amounts = styled.compactMap(\.amount)
            guard let low = amounts.min(), let high = amounts.max(), low < high, case .number = first else { return nil }
            let ticks = NumberTicks(low: min(low, 0), high: high)
            colors = (0...8).map { index in
                let number = ticks.low + (ticks.high - ticks.low) * Double(index) / 8
                return layout.gradientColor(options.styles.part(number, among: layout.styleValues))
            }
            numbers = ticks.values(in: ticks.low...ticks.high).map {
                ($0.formatted(.number.locale(layout.locale).precision(.fractionLength(ticks.decimals))), ($0 - ticks.low) / (ticks.high - ticks.low))
            }
            size = CGSize(width: Self.gradientWidth + 2 * ChartLayout.gap, height: 36)
            return
        }
        // Values that choose more than one thing are there once.
        var values: [PlotValue] = []
        for value in (layout.styleValues.isEmpty ? [] : styled) + layout.symbolValues + layout.lineValues where !values.contains(value) { values.append(value) }
        guard !values.isEmpty else { return nil }
        let isColumn = [.leading, .trailing].contains(options.legend.position)
        var x = 0.0, y = 0.0
        for value in values {
            guard case .category(let name) = value else { continue }
            let width = Self.symbolWidth + Self.symbolGap + layout.measure(Text(verbatim: name).font(ChartLayout.labelFont)).width
            if x > 0, isColumn || x + width > layout.size.width { (x, y) = (0, y + ChartLayout.textHeight + (isColumn ? Self.itemGap : ChartLayout.gap)) }
            items.append(Item(name: name, style: layout.styleValues.contains(value) ? layout.style(for: value) ?? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(Color.accentColor),
                              symbol: (layout.symbolValues.contains(value) ? layout.symbol(for: value) : nil) ?? AnyChartSymbolShape(.circle),
                              line: layout.lineValues.contains(value) ? layout.lineStyle(for: value) : nil, origin: CGPoint(x: x, y: y)))
            x += width + Self.itemGap
            size.width = max(size.width, x - Self.itemGap)
        }
        size.height = y + ChartLayout.textHeight + 0.32
    }

    mutating func place(in chart: CGRect, plot: CGRect, side: AnnotationPosition, alignment: Alignment?) {
        let isBeside = side == .leading || side == .trailing || side == .overlay
        let horizontal = alignment?.horizontal ?? (side.isAfter ? .trailing : .leading), vertical = alignment?.vertical ?? .top
        let room = side == .overlay ? plot : chart
        origin.x = horizontal == .leading ? room.minX : horizontal == .center ? room.midX - size.width / 2 : room.maxX - size.width
        if isBeside {
            if side != .overlay { origin.x = side == .leading ? chart.minX : chart.maxX - size.width }
            origin.y = vertical == .top ? plot.minY : vertical == .bottom ? plot.maxY - size.height : plot.midY - size.height / 2
        } else {
            origin.y = side.isAbove && side != .automatic ? chart.minY : chart.maxY - size.height
        }
    }
}

struct LegendView: View {
    let legend: Legend

    var body: some View {
        if let view = legend.view {
            // The style the marks have by themselves, as Swift Charts gives it.
            view.foregroundStyle(Color.accentColor).measured("legend")
        } else if !legend.colors.isEmpty {
            ZStack(alignment: .topLeading) {
                Rectangle().fill(LinearGradient(colors: legend.colors, startPoint: .leading, endPoint: .trailing))
                    .frame(width: Legend.gradientWidth, height: 12).offset(x: ChartLayout.gap, y: 4)
                ForEach(legend.numbers.indices, id: \.self) { index in
                    let x = ChartLayout.gap + legend.numbers[index].part * Legend.gradientWidth
                    Rectangle().fill(Color.gray.opacity(0.5)).frame(width: 1, height: 4).position(x: x, y: 18)
                    Text(verbatim: legend.numbers[index].text).font(ChartLayout.labelFont).foregroundStyle(.secondary)
                        .fixedSize().position(x: x, y: 29)
                }
            }
            .frame(width: legend.size.width, height: legend.size.height, alignment: .topLeading)
        } else {
            ZStack(alignment: .topLeading) {
                ForEach(legend.items.indices, id: \.self) { index in
                    let item = legend.items[index]
                    symbol(item).offset(x: item.origin.x, y: item.origin.y)
                    Text(verbatim: item.name).font(ChartLayout.labelFont).foregroundStyle(.secondary).fixedSize()
                        .offset(x: item.origin.x + Legend.symbolWidth + Legend.symbolGap, y: item.origin.y)
                }
            }
            .frame(width: legend.size.width, height: legend.size.height, alignment: .topLeading)
        }
    }

    @ViewBuilder private func symbol(_ item: Legend.Item) -> some View {
        let middle = CGPoint(x: Legend.symbolWidth / 2, y: ChartLayout.textHeight / 2)
        if let line = item.line {
            Path { $0.move(to: CGPoint(x: 0, y: middle.y)); $0.addLine(to: CGPoint(x: Legend.symbolWidth, y: middle.y)) }.stroke(item.style, style: line)
        } else {
            item.symbol.path(at: middle, area: 48, size: nil).fill(item.style)
        }
    }
}
