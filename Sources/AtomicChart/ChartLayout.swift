import AtomicUI
import Foundation

/// A mark with its values one over another already.
struct PlacedMark {
    var mark: Mark
    /// The end that is free, which has round corners: not where another one goes on, or at zero.
    var roundsStart = false
    var roundsEnd = true
    /// The angles of a slice, as parts of the whole.
    var slice: ClosedRange<Double>?
}

/// A label of an axis, where it goes.
struct PlacedLabel {
    var view: AnyView
    /// The corner or side of the label that is at `point`.
    var anchor: Alignment
    var point: CGPoint
    var angle = 0.0
    /// What its size is told by, if it isn't known.
    var name: String?
}

struct PlacedLine {
    var from: CGPoint
    var to: CGPoint
    var stroke: StrokeStyle
    var style: AnyShapeStyle
}

/// Where everything in a chart goes, in the coordinates of the chart.
struct ChartLayout {
    static let labelFont = Font.system(size: 11)
    static let textHeight = 14.0
    static let gap = 4.0

    let options: ChartOptions
    let size: CGSize
    /// Measures a text, on whole pixels.
    let measure: (Text) -> CGSize
    let locale: Locale
    /// The sizes of the views that aren't texts, by their names.
    let sizes: [String: CGSize]

    private(set) var marks: [PlacedMark] = []
    private(set) var x = AxisScale(kind: .number)
    private(set) var y = AxisScale(kind: .number)
    private(set) var plot = CGRect.zero
    private(set) var lines: [PlacedLine] = []
    private(set) var labels: [PlacedLabel] = []
    private(set) var titles: [PlacedLabel] = []
    private(set) var legend: Legend?
    /// How far the marks go from the top of their category, when its name is there.
    private(set) var bandInset = 0.0
    /// The values that choose styles, symbols, lines and sizes.
    private(set) var styleValues: [PlotValue] = []
    private(set) var symbolValues: [PlotValue] = []
    private(set) var lineValues: [PlotValue] = []
    private(set) var sizeValues: [PlotValue] = []
    private(set) var hasLines = false
    private(set) var positionKeyIndex: [PlotValue: Int] = [:]
    private(set) var gradient: [Color] = []
    var isPie: Bool { !marks.isEmpty && marks.allSatisfy { $0.mark.kind == .sector } }

    init(_ content: [Mark], options: ChartOptions, size: CGSize, locale: Locale, sizes: [String: CGSize] = [:], measure: @escaping (Text) -> CGSize) {
        (self.options, self.size, self.locale, self.sizes, self.measure) = (options, size, locale, sizes, measure)
        marks = Self.stacked(content)
        hasLines = content.contains { $0.kind == .line }
        styleValues = Self.distinct(content.compactMap { $0.styleKey?.key })
        symbolValues = Self.distinct(content.compactMap { $0.symbolKey?.key })
        lineValues = Self.distinct(content.compactMap { $0.lineKey?.key })
        sizeValues = Self.distinct(content.compactMap { $0.symbolSizeKey?.key })
        let positionKeys = Self.distinct(marks.compactMap { $0.mark.position?.key })
        positionKeyIndex = Dictionary(uniqueKeysWithValues: positionKeys.enumerated().map { ($0.element, $0.offset) })
        let givenGradient = options.styles.values?.compactMap { style in
            Mirror(reflecting: style).children.first { $0.label == "color" }.flatMap { ($0.value as? Color) }
        }
        if let givenGradient, givenGradient.count > 1 {
            gradient = givenGradient
        } else {
            gradient = [Color.accentColor.opacity(0.165), Color.accentColor]
        }
        arrange()
    }

    private static func distinct(_ values: [PlotValue]) -> [PlotValue] {
        var seen = Set<PlotValue>()
        return values.filter { seen.insert($0).inserted }
    }

    // MARK: Stacking

    private struct StackKey: Hashable {
        var kind: Mark.Kind
        var isHorizontal: Bool
        var place: PlotValue?
        var position: PlotValue?
    }

    /// Puts each bar and area from the end of the ones before it at the same place, and the slices one after another.
    private static func stacked(_ marks: [Mark]) -> [PlacedMark] {
        var placed = marks.map { PlacedMark(mark: $0) }
        var stacks: [StackKey: [Int]] = [:], order: [StackKey] = []
        func amount(_ index: Int) -> Double {
            let mark = marks[index]
            return (mark.kind == .sector || mark.isHorizontal ? mark.x : mark.y).datum?.value.amount ?? 0
        }
        for (index, mark) in marks.enumerated() where [.bar, .area, .sector].contains(mark.kind) {
            let isHorizontal = mark.isHorizontal, along = isHorizontal || mark.kind == .sector ? mark.x : mark.y
            guard let datum = along.datum, case .number = datum.value, datum.end == nil else {
                placed[index].roundsStart = true
                continue
            }
            let key = StackKey(kind: mark.kind, isHorizontal: isHorizontal, place: mark.kind == .sector ? nil : (isHorizontal ? mark.y : mark.x).datum?.value,
                               position: mark.position?.key)
            if stacks[key] == nil { order.append(key) }
            stacks[key, default: []].append(index)
        }
        for key in order {
            let indices = stacks[key]!, method = marks[indices[0]].stacking
            let total = indices.reduce(0) { $0 + abs(amount($1)) }
            if key.kind == .sector {
                var start = 0.0
                for index in indices {
                    let part = total > 0 ? max(amount(index), 0) / total : 0
                    placed[index].slice = start...(start + part)
                    start += part
                }
                continue
            }
            let scale = method == .normalized && total > 0 ? 100 / total : 1
            var up = method == .center ? -total / 2 : 0, down = 0.0
            var lastUp: Int?, lastDown: Int?
            for index in indices {
                let value = amount(index) * scale
                var ends = (0.0, value)
                if method != .unstacked {
                    if value >= 0 || method == .center {
                        ends = (up, up + abs(value))
                        up = ends.1
                        if value != 0 { lastUp = index }
                    } else {
                        ends = (down, down + value)
                        down = ends.1
                        lastDown = index
                    }
                    placed[index].roundsEnd = false
                }
                let isInteger = (key.isHorizontal ? marks[index].x : marks[index].y).datum?.isInteger == true && method == .standard
                func datum(_ value: Double) -> Datum { Datum(value: .number(value), isInteger: isInteger) }
                let place = Place.between(datum(ends.0), datum(ends.1))
                if key.isHorizontal { placed[index].mark.x = place } else { placed[index].mark.y = place }
            }
            if let lastUp { placed[lastUp].roundsEnd = true }
            if let lastDown { placed[lastDown].roundsEnd = true }
            if method == .center, let first = indices.first { placed[first].roundsStart = true }
        }
        return placed
    }

    // MARK: Domains

    /// The scale of an axis, whose places are set later.
    private func scale(_ axis: Axis, options: AxisOptions, marks specs: [AxisMarksSpec], room: Double) -> AxisScale {
        let data = marks.filter { $0.mark.kind != .sector }.flatMap { (axis == .horizontal ? $0.mark.x : $0.mark.y).data }
        var scale = AxisScale(kind: .number, type: options.scale.type ?? .linear)
        var asked: [PlotValue]?, includesZero: Bool?, isReversed = false
        var change: ((_ScaleValues) -> _ScaleValues)?
        switch options.scale.domain {
        case .values(let values)?: asked = values.values
        case .automatic(let zero, let reversed, let modify)?: (includesZero, isReversed, change) = (zero, reversed ?? false, modify)
        case nil: break
        }
        let first = data.first?.value ?? asked?.first
        scale.isEmpty = first == nil
        if case .category = first {
            scale.kind = .category
            var names = asked ?? Self.distinct(data.map(\.value))
            if let change { names = change(_ScaleValues(values: names)).values }
            scale.categories = names.compactMap { if case .category(let name) = $0 { name } else { nil } }
            if isReversed { scale.categories.reverse() }
            return scale
        }
        if case .date = first { scale.kind = .date }
        scale.isInteger = !data.isEmpty && data.allSatisfy(\.isInteger)
        if let asked, let low = asked.first?.amount, let high = asked.last?.amount {
            (scale.low, scale.high) = (low, high)
            return scale
        }
        let amounts = data.flatMap { [$0.value.amount, $0.end?.amount] }.compactMap { $0 }.filter(\.isFinite)
        var low = amounts.min() ?? 0, high = amounts.max() ?? 1
        if scale.type.storage == .log {
            let positive = amounts.filter { $0 > 0 }
            (low, high) = (positive.min() ?? 1, positive.max() ?? 10)
        } else if scale.kind == .number, includesZero ?? true {
            (low, high) = (min(low, 0), max(high, 0))
        }
        if let change {
            func value(_ amount: Double) -> PlotValue { scale.kind == .date ? .date(Date(timeIntervalSinceReferenceDate: amount)) : .number(amount) }
            let changed = change(_ScaleValues(values: [value(low), value(high)])).values.compactMap(\.amount)
            (low, high) = (changed.min() ?? low, changed.max() ?? high)
        }
        if axis == .vertical, scale.kind == .number, room > 0 { high = makingRoom(low: low, high: high, in: room) }
        if low == high { high = low + (scale.kind == .date ? 86400 : 1) }
        if scale.kind == .number, let values = specs.first?.values {
            if scale.type.storage == .log {
                (low, high) = (pow(10, (log10(low) + 1e-9).rounded(.down)), pow(10, (log10(high) - 1e-9).rounded(.up)))
            } else if let ticks = numberTicks(values, low, high, isInteger: scale.isInteger) {
                if values.roundsLower ?? true { low = ticks.low }
                if values.roundsUpper ?? true { high = ticks.high }
            }
        }
        (scale.low, scale.high) = isReversed ? (high, low) : (low, high)
        return scale
    }

    /// How far the domain goes for the views over the marks to fit.
    private func makingRoom(low: Double, high: Double, in room: Double) -> Double {
        var highest = high
        for (number, placed) in marks.enumerated() {
            for (index, annotation) in placed.mark.annotations.enumerated() where annotation.position.isAbove && placed.mark.kind != .rule {
                let view = annotation.text.map { measure($0) } ?? sizes["mark \(number) \(index)"] ?? CGSize(width: 0, height: Self.textHeight)
                let height = Double(view.height) + Double(annotation.spacing ?? CGFloat(Self.gap))
                let top = (placed.mark.y.data.compactMap(\.value.amount).max() ?? high) - low
                if height < room { highest = max(highest, low + top * room / (room - height)) }
            }
        }
        return highest
    }

    private func numberTicks(_ values: AxisMarkValues, _ low: Double, _ high: Double, isInteger: Bool) -> NumberTicks? {
        switch values.storage {
        case .automatic(let count, let stride):
            NumberTicks(low: low, high: high, desiredCount: count ?? NumberTicks.automaticCount, minimumStep: max(stride, isInteger ? 1 : 0))
        case .stride(let step): step > 0 ? NumberTicks(low: low, high: high, step: step) : nil
        default: nil
        }
    }

    /// The values an axis shows, and how it writes them.
    private func values(_ spec: AxisMarksSpec, _ scale: AxisScale) -> (values: [PlotValue], text: (PlotValue) -> String) {
        func plain(_ value: PlotValue) -> String {
            switch value {
            case .category(let name): name
            case .number(let number): number.formatted(.number.locale(locale).precision(.fractionLength(0...6)))
            case .date(let date): date.formatted(Date.FormatStyle(locale: locale).month(.abbreviated).day())
            }
        }
        if case .values(let values) = spec.values.storage { return (values.filter { scale.position($0) != nil }, plain) }
        switch scale.kind {
        case .category: return (scale.domain, plain)
        case .number:
            if scale.type.storage == .log {
                let first = (log10(scale.range.lowerBound) - 1e-9).rounded(.up), last = (log10(scale.range.upperBound) + 1e-9).rounded(.down)
                guard first.isFinite, last >= first else { return ([], plain) }
                return (stride(from: first, through: last, by: 1).map { .number(pow(10, $0)) }, plain)
            }
            guard let ticks = numberTicks(spec.values, scale.range.lowerBound, scale.range.upperBound, isInteger: scale.isInteger) else { return ([], plain) }
            let decimals = ticks.decimals
            return (ticks.values(in: scale.range).map { .number($0 == 0 ? 0 : $0) }, {
                guard case .number(let number) = $0, number != 0 else { return plain($0) }
                return number.formatted(.number.locale(locale).precision(.fractionLength(decimals)))
            })
        case .date:
            let range = Date(timeIntervalSinceReferenceDate: scale.range.lowerBound)...Date(timeIntervalSinceReferenceDate: scale.range.upperBound)
            var calendar = Calendar.current, ticks: DateTicks
            switch spec.values.storage {
            case .dates(let asked, let own): (ticks, calendar) = (asked, own ?? calendar)
            case .automatic(let count, _): ticks = .best(for: range, desiredCount: count ?? NumberTicks.automaticCount, calendar: calendar)
            default: ticks = .best(for: range, calendar: calendar)
            }
            return (ticks.dates(in: range, calendar: calendar).map { .date($0) }, {
                if case .date(let date) = $0 { ticks.text(date, locale: locale) } else { "" }
            })
        }
    }

    // MARK: Axes

    /// A piece at one value of an axis, ready to be put in its place.
    private struct Resolved {
        var value: PlotValue
        var piece: AxisPiece
        var view: AnyView?
        var text = ""
        var size = CGSize.zero
        var name: String?
    }

    private struct ResolvedAxis {
        var spec: AxisMarksSpec
        var pieces: [Resolved]
        var isLast: (PlotValue) -> Bool
        /// The size of the largest label.
        var label: CGSize
        var position: AxisMarkPosition.Storage
        var isInset: Bool
        var spacing: Double
    }

    private func resolve(_ spec: AxisMarksSpec, _ axis: Axis, _ scale: AxisScale, named number: Int) -> ResolvedAxis {
        let (values, text) = values(spec, scale)
        let isHorizontal = axis == .horizontal
        var pieces: [Resolved] = [], largest = CGSize.zero, offsets = true, spacing: Double?
        for (index, value) in values.enumerated() {
            let made = spec.content?(AxisValue(value: value, index: index, count: values.count)) ?? {
                var label = AxisLabel()
                if let format = spec.format { label.content = .format(format) }
                return [AxisPiece(kind: .grid, stroke: spec.stroke)] + (isHorizontal ? [AxisPiece(kind: .tick(.automatic), stroke: spec.stroke)] : [])
                    + [AxisPiece(kind: .label(label))]
            }()
            for piece in made {
                var resolved = Resolved(value: value, piece: piece)
                if case .label(let label) = piece.kind {
                    let shown: Text?
                    switch label.content {
                    case .automatic: shown = Text(verbatim: text(value))
                    case .format(let format): shown = format(value).map { Text(verbatim: $0) }
                    case .view(let view, let text): (resolved.view, shown) = (view, text)
                    }
                    let font = piece.font ?? Self.labelFont
                    if let shown {
                        resolved.size = measure(shown.font(font))
                        resolved.view = AnyView(shown.font(font))
                    } else if resolved.view != nil {
                        resolved.name = "\(axis) \(number) \(index)"
                        resolved.size = sizes[resolved.name!] ?? CGSize(width: 0, height: Self.textHeight)
                    }
                    if label.orientation.isVertical { resolved.size = CGSize(width: resolved.size.height, height: resolved.size.width) }
                    resolved.view = resolved.view.map { AnyView($0.foregroundStyle(piece.style ?? AnyShapeStyle(.secondary)).font(font)) }
                    largest = CGSize(width: max(largest.width, resolved.size.width), height: max(largest.height, resolved.size.height))
                    offsets = label.offsetsMarks ?? true
                    spacing = (isHorizontal ? label.verticalSpacing : label.horizontalSpacing).map { Double($0) } ?? spacing
                }
                pieces.append(resolved)
            }
        }
        var position = spec.position.storage
        if isHorizontal { if position != .top { position = .bottom } } else if position != .leading { position = .trailing }
        // The names of the rows go in them, over what they have.
        let isNamed = !isHorizontal && scale.kind == .category && [.automatic, .aligned].contains(spec.preset.storage)
        let last = values.last
        return ResolvedAxis(spec: spec, pieces: pieces, isLast: { $0 == last }, label: largest, position: position,
                            isInset: spec.preset.storage == .inset || isNamed && offsets, spacing: spacing ?? Self.gap)
    }

    private mutating func arrange() {
        guard size.width > 0, size.height > 0 else { return }
        let isPie = isPie
        func specs(_ axis: AxisOptions) -> [AxisMarksSpec] { axis.visibility == .hidden || isPie ? [] : axis.marks ?? [AxisMarksSpec()] }
        let xMarks = specs(options.x), yMarks = specs(options.y)
        var top = 0.0, bottom = 0.0, leading = 0.0, trailing = 0.0

        legend = Legend(self)
        let legendSize = legend?.size ?? .zero, legendGap = Double(options.legend.spacing ?? Self.gap)
        let side = options.legend.position
        if legend != nil {
            if side.isAbove, side != .automatic { top += legendSize.height + legendGap }
            else if side == .leading { leading += legendSize.width + 8 }
            else if side == .trailing { trailing += legendSize.width + 8 }
            else if side != .overlay { bottom += legendSize.height + legendGap }
        }

        // The titles, beyond the labels.
        func height(_ title: AxisTitle) -> CGSize {
            title.text.map { measure($0.font(Self.labelFont)) } ?? sizes["title \(titles.count)"] ?? CGSize(width: 0, height: Self.textHeight)
        }
        func placed(_ title: AxisTitle, isAbove: Bool, y: Double, trailing isTrailing: Bool) -> PlacedLabel {
            let view = AnyView(title.view.font(Self.labelFont).foregroundStyle(.secondary))
            let alignment = title.alignment?.horizontal ?? (isTrailing ? .trailing : .leading)
            let x = alignment == .leading ? 0 : alignment == .center ? size.width / 2 : size.width
            return PlacedLabel(view: view, anchor: Alignment(horizontal: alignment, vertical: isAbove ? .top : .bottom), point: CGPoint(x: x, y: y),
                               name: title.text == nil ? "title \(titles.count)" : nil)
        }
        if !isPie {
            for (title, isX) in options.x.titles.map({ ($0, true) }) + options.y.titles.map({ ($0, false) }) {
                let size = height(title), room = size.height + Double(title.spacing ?? 8)
                let isLeadingAxis = yMarks.first?.position.storage == .leading
                if title.position == .leading || title.position == .trailing {
                    let isLeading = title.position == .leading, width = size.height + Double(title.spacing ?? 8)
                    let view = AnyView(title.view.font(Self.labelFont).foregroundStyle(.secondary))
                    titles.append(PlacedLabel(view: view, anchor: .center, point: CGPoint(
                        x: isLeading ? leading + size.height / 2 : self.size.width - trailing - size.height / 2, y: self.size.height / 2), angle: -90, name: title.text == nil ? "title \(titles.count)" : nil))
                    if isLeading { leading += width } else { trailing += width }
                } else if title.position.isBelow || title.position == .automatic && isX {
                    titles.append(placed(title, isAbove: false, y: self.size.height - bottom, trailing: false))
                    bottom += room
                } else {
                    titles.append(placed(title, isAbove: true, y: top, trailing: !isX && !isLeadingAxis))
                    top += room
                }
            }
        }

        // The labels of each axis need the scale, and it needs the room there is but for the labels.
        let labelRoom = xMarks.isEmpty ? 0 : Self.textHeight + Self.gap
        x = scale(.horizontal, options: options.x, marks: xMarks, room: 0)
        y = scale(.vertical, options: options.y, marks: yMarks, room: size.height - top - bottom - labelRoom)
        let xAxes = xMarks.enumerated().map { resolve($1, .horizontal, x, named: $0) }, yAxes = yMarks.enumerated().map { resolve($1, .vertical, y, named: $0) }
        for axis in xAxes where !axis.isInset && axis.label.height > 0 {
            if axis.position == .top { top += axis.label.height + axis.spacing } else { bottom += axis.label.height + axis.spacing }
        }
        for axis in yAxes where axis.label.width > 0 {
            // The labels inside of the plot still are apart from its side, but for the names of the rows.
            if axis.isInset, axis.spec.preset.storage != .inset { continue }
            let room = (axis.isInset ? 0 : axis.label.width.rounded(.up)) + axis.spacing
            if axis.position == .leading { leading += room } else { trailing += room }
        }
        plot = CGRect(x: leading, y: top, width: max(size.width - leading - trailing, 0), height: max(size.height - top - bottom, 0))
        if y.kind == .category, let axis = yAxes.first(where: { $0.isInset && $0.label.height > 0 }) { bandInset = axis.label.height + Self.gap }

        func ends(_ range: _PositionRange, _ length: Double) -> (Double, Double) {
            switch range {
            case .plot(let start, let end): (Double(start), length - Double(end))
            case .points(let start, let end): (Double(start), Double(end))
            }
        }
        (x.start, x.end) = ends(options.x.scale.range, plot.width)
        let (start, end) = ends(options.y.scale.range, plot.height)
        (y.start, y.end) = y.kind == .category ? (start, end) : (plot.height - start, plot.height - end)

        for axis in xAxes { place(axis, .horizontal) }
        for axis in yAxes { place(axis, .vertical) }
        let plot = plot, chart = CGRect(origin: .zero, size: size), options = options
        legend?.place(in: chart, plot: plot, side: side, alignment: options.legend.alignment)
    }

    /// Puts the lines, ticks and labels of an axis beside the plot.
    private mutating func place(_ axis: ResolvedAxis, _ direction: Axis) {
        let isHorizontal = direction == .horizontal, scale = isHorizontal ? x : y
        let grey = AnyShapeStyle(.tertiary)
        let dashes = StrokeStyle(lineWidth: 0.5, dash: [3, 3])
        let isBefore = axis.position == .top || axis.position == .leading
        var free = -Double.infinity
        func point(_ along: Double, _ across: Double) -> CGPoint {
            isHorizontal ? CGPoint(x: plot.minX + along, y: across) : CGPoint(x: across, y: plot.minY + along)
        }
        let edges = isHorizontal ? (plot.minY, plot.maxY) : (plot.minX, plot.maxX)
        let distinctAxisValues = Self.distinct(axis.pieces.map(\.value))
        let distinctAxisIndex = Dictionary(uniqueKeysWithValues: distinctAxisValues.enumerated().map { ($0.element, $0.offset) })
        for resolved in axis.pieces {
            let piece = resolved.piece, room: ClosedRange<Double>?
            if case .category(let name) = resolved.value { room = scale.band(name) } else { room = nil }
            guard let position = scale.position(resolved.value) else { continue }
            let offset = piece.offset
            func add(_ along: Double, _ from: Double, _ to: Double) {
                var line = PlacedLine(from: point(along, from), to: point(along, to), stroke: piece.stroke ?? (isHorizontal ? dashes : StrokeStyle(lineWidth: 0.5)),
                                      style: piece.style ?? grey)
                line.from.x += offset.width; line.to.x += offset.width
                line.from.y += offset.height; line.to.y += offset.height
                lines.append(line)
            }
            /// Where the lines of the value go: at its place, or at both ends of its room.
            var places: [Double] {
                guard let room, piece.isCentered != true else { return [position] }
                return axis.isLast(resolved.value) ? [room.lowerBound, room.upperBound] : [room.lowerBound]
            }
            switch piece.kind {
            case .grid: places.forEach { add($0, edges.0, edges.1) }
            case .tick(let length):
                let past: Double = switch length.storage {
                case .automatic: isHorizontal ? axis.label.height + axis.spacing : Self.gap
                case .fixed(let length): Double(length)
                case .label(let past): (isHorizontal ? resolved.size.height : resolved.size.width) + axis.spacing + Double(past)
                case .longestLabel(let past): (isHorizontal ? axis.label.height : axis.label.width) + axis.spacing + Double(past)
                }
                for place in places {
                    let edge = isBefore ? edges.0 : edges.1, outwards = isBefore ? -past : past
                    add(place, edge, edge + (axis.isInset ? -outwards : outwards))
                }
            case .label(let label):
                guard let view = resolved.view else { continue }
                let length = resolved.size
                let angle = label.orientation.storage == .vertical ? 90.0 : label.orientation.storage == .verticalReversed ? -90 : 0
                var at: CGPoint, anchor: Alignment
                if isHorizontal {
                    let isCentered = piece.isCentered ?? (room != nil), across = isBefore ? edges.0 - axis.spacing : edges.1 + axis.spacing
                    let spacing = Double(label.horizontalSpacing ?? Self.gap)
                    var middle = position
                    if isCentered, room == nil { middle = center(after: resolved.value, values: distinctAxisValues, indexMap: distinctAxisIndex, scale) ?? position }
                    let start = isCentered ? middle - length.width / 2 : position + spacing
                    if case .disabled = label.collision.storage {} else {
                        // A label that would go past the plot, or over the one before, is left out.
                        var apart = 0.0
                        if case .greedy(let spacing?) = label.collision.storage { apart = Double(spacing) }
                        guard start + length.width <= plot.width + (isCentered ? length.width / 2 : 0), start >= free + apart else { continue }
                        free = start + length.width
                    }
                    let insetAcross = isBefore ? edges.0 + axis.spacing : edges.1 - axis.spacing
                    at = point(start, axis.isInset ? insetAcross : across)
                    anchor = Alignment(horizontal: .leading, vertical: isBefore == axis.isInset ? .top : .bottom)
                    if angle != 0 { (at, anchor) = (CGPoint(x: at.x + length.width / 2, y: at.y + (anchor.vertical == .top ? 1 : -1) * length.height / 2), .center) }
                } else if axis.isInset, let room {
                    at = CGPoint(x: isBefore || axis.spec.position.storage != .trailing ? plot.minX + Self.gap : plot.maxX - Self.gap, y: plot.minY + room.lowerBound + Self.gap)
                    anchor = isBefore || axis.spec.position.storage != .trailing ? .topLeading : .topTrailing
                } else if axis.isInset {
                    at = CGPoint(x: isBefore ? edges.0 + axis.spacing : edges.1 - axis.spacing, y: plot.minY + position - Self.gap)
                    anchor = isBefore ? .bottomLeading : .bottomTrailing
                } else {
                    let middle = piece.isCentered == true && room == nil ? center(after: resolved.value, values: distinctAxisValues, indexMap: distinctAxisIndex, scale) ?? position : position
                    at = CGPoint(x: isBefore ? edges.0 - axis.spacing : edges.1 + axis.spacing, y: plot.minY + middle)
                    anchor = isBefore ? .trailing : .leading
                    if angle != 0 { (at, anchor) = (CGPoint(x: at.x + (isBefore ? -1 : 1) * length.width / 2, y: at.y), .center) }
                }
                at.x += offset.width
                at.y += offset.height
                labels.append(PlacedLabel(view: view, anchor: anchor, point: at, angle: angle, name: resolved.name))
            }
        }
    }

    /// Half way from a value of an axis to the next one.
    private func center(after value: PlotValue, values: [PlotValue], indexMap: [PlotValue: Int], _ scale: AxisScale) -> Double? {
        guard let index = indexMap[value], let here = scale.position(value) else { return nil }
        if values.indices.contains(index + 1), let next = scale.position(values[index + 1]) { return (here + next) / 2 }
        return (here + scale.end) / 2
    }

    // MARK: Places of the marks

    /// The part of an axis a mark takes up, in the plot.
    private func extent(_ place: Place, _ scale: AxisScale, _ dimension: MarkDimension, of mark: Mark, _ axis: Axis, length: Double, fixed: Double) -> ClosedRange<Double>? {
        switch place {
        case .points(let start, let end):
            let start = Double(start ?? 0), end = Double(end ?? length)
            return min(start, end)...max(start, end)
        case .between(let first, let second):
            // Zero has no place in some scales: from where they start.
            func at(_ datum: Datum) -> Double? {
                scale.room(datum).map { ($0.lowerBound + $0.upperBound) / 2 } ?? scale.position(datum.value).map { $0.isFinite ? $0 : scale.start }
            }
            guard let a = at(first), let b = at(second) else { return nil }
            return min(a, b)...max(a, b)
        case .at(let datum):
            guard var room = scale.room(datum) else {
                guard let middle = scale.position(datum.value) else { return nil }
                if case .automatic = dimension.storage { return (middle - fixed / 2)...(middle + fixed / 2) }
                return dimension.span(in: (middle - fixed / 2)...(middle + fixed / 2))
            }
            if axis == .vertical, scale.kind == .category, bandInset < room.upperBound - room.lowerBound {
                room = (room.lowerBound + bandInset)...room.upperBound
            }
            return dimension.span(in: beside(room, mark, axis))
        }
    }

    /// The part of the room of a value that is for a mark, beside the ones in other positions.
    private func beside(_ room: ClosedRange<Double>, _ mark: Mark, _ axis: Axis) -> ClosedRange<Double> {
        guard let key = mark.position?.key else { return room }
        let own: Axis = mark.positionAxis ?? (mark.isHorizontal || (x.kind != .category && y.kind == .category) ? .vertical : .horizontal)
        guard own == axis else { return room }
        guard let index = positionKeyIndex[key] else { return room }
        let all = mark.positionSpan.span(in: room), part = (all.upperBound - all.lowerBound) / Double(positionKeyIndex.count)
        return (all.lowerBound + part * Double(index))...(all.lowerBound + part * Double(index + 1))
    }

    /// The rectangle of a bar, a rectangle or a rule, in the plot.
    func rect(of placed: PlacedMark) -> CGRect? {
        let mark = placed.mark, width = plot.width, height = plot.height, fixed = mark.kind == .rule ? 0 : 8.0
        let isRule = mark.kind == .rule
        guard var across = extent(mark.x, x, isRule ? .fixed(0) : mark.width, of: mark, .horizontal, length: width, fixed: fixed),
              var down = extent(mark.y, y, isRule ? .fixed(0) : mark.height, of: mark, .vertical, length: height, fixed: fixed) else { return nil }
        across = moved(across, mark.offset.leading, mark.offset.trailing)
        down = moved(down, mark.offset.top, mark.offset.bottom)
        return CGRect(x: across.lowerBound, y: down.lowerBound, width: across.upperBound - across.lowerBound, height: down.upperBound - down.lowerBound)
    }

    private func moved(_ range: ClosedRange<Double>, _ start: CGFloat, _ end: CGFloat) -> ClosedRange<Double> {
        let a = range.lowerBound + Double(start), b = range.upperBound + Double(end)
        return min(a, b)...max(a, b)
    }

    /// The middle of a mark along both axes: where its symbol goes.
    func point(of placed: PlacedMark) -> CGPoint? {
        let mark = placed.mark
        func middle(_ place: Place, _ scale: AxisScale, _ axis: Axis, _ length: Double) -> Double? {
            switch place {
            case .at(let datum):
                guard var room = scale.room(datum) else { return scale.position(datum.value) }
                if axis == .vertical, scale.kind == .category, bandInset < room.upperBound - room.lowerBound { room = (room.lowerBound + bandInset)...room.upperBound }
                room = beside(room, mark, axis)
                return (room.lowerBound + room.upperBound) / 2
            case .between(let first, let second):
                guard let a = scale.position(first.value), let b = scale.position(second.value) else { return nil }
                return (a + b) / 2
            case .points(let start, _): return start.map { Double($0) } ?? length / 2
            }
        }
        guard let x = middle(mark.x, x, .horizontal, plot.width), let y = middle(mark.y, y, .vertical, plot.height), x.isFinite, y.isFinite else { return nil }
        return CGPoint(x: x + mark.offset.leading, y: y + mark.offset.top)
    }

    /// The two edges of an area at a mark.
    func edges(of placed: PlacedMark) -> (CGPoint, CGPoint)? {
        let mark = placed.mark
        guard let middle = point(of: placed) else { return nil }
        if case .between(let first, let second) = mark.y, let a = y.position(first.value), let b = y.position(second.value) {
            return (CGPoint(x: middle.x, y: a.isFinite ? a : y.start), CGPoint(x: middle.x, y: b))
        }
        if case .between(let first, let second) = mark.x, let a = x.position(first.value), let b = x.position(second.value) {
            return (CGPoint(x: a.isFinite ? a : x.start, y: middle.y), CGPoint(x: b, y: middle.y))
        }
        return nil
    }

    // MARK: Pies

    var pie: (center: CGPoint, radius: Double) { (CGPoint(x: plot.width / 2, y: plot.height / 2), min(plot.width, plot.height) / 2) }

    func radii(of mark: Mark) -> (inner: Double, outer: Double) {
        let radius = pie.radius, outer = mark.outerRadius.radius(of: radius, automatic: radius)
        return (max(mark.innerRadius.radius(of: radius, automatic: 0), 0), max(outer, 0))
    }

    /// The outline of a slice.
    func path(of slice: ClosedRange<Double>, _ mark: Mark) -> Path {
        let (center, _) = pie, (inner, outer) = radii(of: mark)
        return Path.slice(center: center, inner: inner, outer: outer, from: slice.lowerBound * 2 * .pi - .pi / 2, to: slice.upperBound * 2 * .pi - .pi / 2,
                          inset: Double(mark.angularInset), corner: Double(mark.cornerRadius ?? 0))
    }

    /// The value of the slice at an angle: how much there is until there.
    func value(atPart part: Double) -> PlotValue? {
        let total = marks.reduce(0) { $0 + max($1.mark.x.datum?.value.amount ?? 0, 0) }
        return isPie ? .number(part * total) : nil
    }

    // MARK: Styles

    static let palette: [AnyShapeStyle] = [.blue, .green, .orange, .purple, .red, .teal, .yellow].map { (color: Color) in AnyShapeStyle(color) }
    static let lineDefaults: [StrokeStyle] = [[], [4, 4], [8, 4], [2, 3], [8, 3, 2, 3]].map {
        StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round, dash: $0)
    }

    func style(for value: PlotValue) -> AnyShapeStyle? {
        guard case .category = value else {
            if options.styles.map != nil { return options.styles(value, among: styleValues, defaults: []) }
            return value.amount.map { AnyShapeStyle(gradientColor(options.styles.part($0, among: styleValues))) }
        }
        return options.styles(value, among: styleValues, defaults: Self.palette)
    }

    func gradientColor(_ part: Double) -> Color {
        let colors = gradient
        guard options.styles.values != nil else { return Color.accentColor.opacity(0.165 + 0.835 * part) }
        let place = part * Double(colors.count - 1), index = min(Int(place), colors.count - 2)
        return colors[index].mix(with: colors[index + 1], by: place - Double(index))
    }

    func style(of mark: Mark) -> AnyShapeStyle {
        mark.style ?? mark.styleKey.flatMap { style(for: $0.key) } ?? AnyShapeStyle(Color.accentColor)
    }

    func symbol(for value: PlotValue) -> AnyChartSymbolShape? {
        options.symbols(value, among: symbolValues, defaults: (hasLines ? BasicChartSymbolShape.forLines : BasicChartSymbolShape.forPoints).map { AnyChartSymbolShape($0) })
    }

    func symbol(of mark: Mark) -> AnyChartSymbolShape? { mark.symbol ?? mark.symbolKey.flatMap { symbol(for: $0.key) } }

    func symbolArea(for value: PlotValue) -> CGFloat? {
        if options.sizes.map != nil { return options.sizes(value, among: sizeValues, defaults: []) }
        if let amount = value.amount {
            let ends = options.sizes.values ?? [20, 400]
            return (ends.first ?? 0) + CGFloat(options.sizes.part(amount, among: sizeValues)) * ((ends.last ?? 0) - (ends.first ?? 0))
        }
        return options.sizes(value, among: sizeValues, defaults: [50, 100, 200, 400])
    }

    func lineStyle(for value: PlotValue) -> StrokeStyle? { options.lines(value, among: lineValues, defaults: Self.lineDefaults) }

    func lineStyle(of mark: Mark) -> StrokeStyle {
        mark.lineStyle ?? mark.lineKey.flatMap { lineStyle(for: $0.key) } ?? StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
    }
}

extension Path {
    /// A piece of a ring from an angle to another, `inset` from its straight sides and with round corners.
    static func slice(center: CGPoint, inner: Double, outer: Double, from: Double, to: Double, inset: Double, corner: Double) -> Path {
        guard outer > inner, to > from else { return Path() }
        if to - from >= 2 * .pi - 1e-9 {
            return Path { path in
                path.addEllipse(in: CGRect(x: center.x - outer, y: center.y - outer, width: 2 * outer, height: 2 * outer))
                guard inner > 0 else { return }
                path.addArc(center: center, radius: inner, startAngle: .zero, endAngle: .degrees(360), clockwise: true)
                path.closeSubpath()
            }
        }
        func at(_ radius: Double, _ angle: Double) -> CGPoint { CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle)) }
        /// How far from its side an arc of `radius` starts for the side to be `distance` away.
        func turn(_ radius: Double, _ distance: Double) -> Double { radius > distance ? asin(distance / radius) : (to - from) / 2 }
        let half = (to - from) / 2
        let round = max(min(corner, (outer - inner) / 2, (outer * sin(min(half, .pi / 2)) - inset) / (1 + sin(min(half, .pi / 2)))), 0)
        let innerRound = inner > 0 ? max(min(round, (inner * sin(min(half, .pi / 2)) - inset) / (1 - sin(min(half, .pi / 2)) + 1e-9)), 0) : 0
        return Path { path in
            func corner(_ radius: Double, _ size: Double, _ angle: Double, _ sign: Double, isOuter: Bool) -> (edge: CGPoint, tip: CGPoint, side: CGPoint, angle: Double) {
                // The center of the corner is `size` inside of the arc and of the side.
                let reach = isOuter ? radius - size : radius + size
                let turned = angle + sign * turn(reach, inset + size), along = reach * cos(turn(reach, inset + size))
                let foot = CGPoint(x: center.x + along * cos(angle) - sign * inset * sin(angle), y: center.y + along * sin(angle) + sign * inset * cos(angle))
                return (at(radius, turned), at(radius, angle + sign * turn(radius, inset)), foot, turned)
            }
            let a = corner(outer, round, from, 1, isOuter: true), b = corner(outer, round, to, -1, isOuter: true)
            guard b.angle > a.angle else { return }
            path.move(to: a.side)
            if round > 0 { path.addArc(tangent1End: a.tip, tangent2End: tangent(a.edge, a.angle, 1), radius: round) } else { path.addLine(to: a.tip) }
            path.addArc(center: center, radius: outer, startAngle: .radians(a.angle), endAngle: .radians(b.angle), clockwise: false)
            if round > 0 { path.addArc(tangent1End: b.tip, tangent2End: b.side, radius: round) } else { path.addLine(to: b.side) }
            if inner > 0 {
                let c = corner(inner, innerRound, to, -1, isOuter: false), d = corner(inner, innerRound, from, 1, isOuter: false)
                path.addLine(to: c.side)
                if innerRound > 0 { path.addQuadCurve(to: c.edge, control: c.tip) } else { path.addLine(to: c.tip) }
                if c.angle > d.angle { path.addArc(center: center, radius: inner, startAngle: .radians(c.angle), endAngle: .radians(d.angle), clockwise: true) }
                if innerRound > 0 { path.addQuadCurve(to: d.side, control: d.tip) } else { path.addLine(to: d.tip) }
            } else {
                // The point where the two sides meet.
                let reach = inset / max(sin(half), 1e-6)
                path.addLine(to: at(min(reach, outer), (from + to) / 2))
            }
            path.closeSubpath()
        }
    }

    private static func tangent(_ point: CGPoint, _ angle: Double, _ length: Double) -> CGPoint {
        CGPoint(x: point.x - sin(angle) * length, y: point.y + cos(angle) * length)
    }
}
