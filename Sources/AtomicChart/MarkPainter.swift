import AtomicUI
import Foundation

/// Draws the lines of the axes and the marks, from the corner of the plot.
struct MarkPainter: @unchecked Sendable {
    let layout: ChartLayout
    private(set) var symbolViews: [(view: AnyView, point: CGPoint)] = []
    private(set) var annotations: [PlacedAnnotation] = []
    /// The marks in the order they are drawn, with the ones of a line or an area together.
    private var groups: [[PlacedMark]] = []

    init(layout: ChartLayout) {
        self.layout = layout
        var indices: [[PlotValue?]: Int] = [:]
        for placed in layout.marks {
            guard placed.mark.kind == .line || placed.mark.kind == .area else { groups.append([placed]); continue }
            let key = [.category(placed.mark.kind == .line ? "line" : "area")] + placed.mark.group
            if let index = indices[key] { groups[index].append(placed) } else {
                indices[key] = groups.count
                groups.append([placed])
            }
        }
        if groups.contains(where: { $0[0].mark.zIndex != 0 }) {
            groups = groups.enumerated().sorted { ($0.element[0].mark.zIndex, $0.offset) < ($1.element[0].mark.zIndex, $1.offset) }.map(\.element)
        }
        for (number, placed) in layout.marks.enumerated() {
            if let view = placed.mark.symbolView, let point = layout.point(of: placed) { symbolViews.append((view, point)) }
            for (index, annotation) in placed.mark.annotations.enumerated() {
                if let target = bounds(of: placed) { annotations.append(PlacedAnnotation(annotation: annotation, target: target, name: annotation.text == nil ? "mark \(number) \(index)" : nil)) }
            }
        }
    }

    private func bounds(of placed: PlacedMark) -> CGRect? {
        switch placed.mark.kind {
        case .bar, .rectangle, .rule: return layout.rect(of: placed)
        case .line, .area:
            if let (_, end) = layout.edges(of: placed) { return CGRect(origin: end, size: .zero) }
            return layout.point(of: placed).map { CGRect(origin: $0, size: .zero) }
        case .point:
            let side = placed.mark.symbolSize ?? CGSize(width: area(of: placed.mark).squareRoot(), height: area(of: placed.mark).squareRoot())
            return layout.point(of: placed).map { CGRect(x: $0.x - side.width / 2, y: $0.y - side.height / 2, width: side.width, height: side.height) }
        case .sector:
            guard let slice = placed.slice else { return nil }
            let (inner, outer) = layout.radii(of: placed.mark), angle = (slice.lowerBound + slice.upperBound) * .pi - .pi / 2, center = layout.pie.center
            return CGRect(x: center.x + (inner + outer) / 2 * cos(angle), y: center.y + (inner + outer) / 2 * sin(angle), width: 0, height: 0)
        }
    }

    private func area(of mark: Mark) -> CGFloat { mark.symbolArea ?? mark.symbolSizeKey.flatMap { layout.symbolArea(for: $0.key) } ?? 48 }

    func draw(in context: inout GraphicsContext) {
        let origin = layout.plot.origin
        for line in layout.lines {
            let path = Path { path in
                path.move(to: CGPoint(x: line.from.x - origin.x, y: line.from.y - origin.y))
                path.addLine(to: CGPoint(x: line.to.x - origin.x, y: line.to.y - origin.y))
            }
            context.stroke(path, with: .style(line.style), style: line.stroke)
        }
        for group in groups { draw(group, in: context) }
    }

    private func draw(_ group: [PlacedMark], in outer: GraphicsContext) {
        var context = outer
        let first = group[0], mark = first.mark
        context.opacity *= mark.opacity
        if let shadow = mark.shadow { context.addFilter(.shadow(color: shadow.color, radius: shadow.radius, x: shadow.x, y: shadow.y)) }
        if mark.blur > 0 { context.addFilter(.blur(radius: mark.blur)) }
        let style = layout.style(of: mark)
        func fill(_ path: Path) {
            var context = context
            if let clip = mark.clip { context.clip(to: clip.path(in: path.boundingRect)) }
            guard mark.alignsWithPlot else { context.fill(path, with: .style(style)); return }
            context.clip(to: path)
            context.fill(Path(CGRect(origin: .zero, size: layout.plot.size)), with: .style(style))
        }
        switch mark.kind {
        case .bar, .rectangle:
            guard let rect = layout.rect(of: first), rect.width > 0, rect.height > 0 else { return }
            fill(outline(rect, first))
        case .rule:
            guard let rect = layout.rect(of: first) else { return }
            let path = Path { path in
                path.move(to: CGPoint(x: rect.minX, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            }
            context.stroke(path, with: .style(style), style: mark.lineStyle ?? mark.lineKey.flatMap { layout.lineStyle(for: $0.key) } ?? StrokeStyle(lineWidth: 2, lineCap: .round))
        case .point:
            guard mark.symbolView == nil, let point = layout.point(of: first) else { return }
            fill((layout.symbol(of: mark) ?? AnyChartSymbolShape(.circle)).path(at: point, area: area(of: mark), size: mark.symbolSize))
        case .sector:
            if let slice = first.slice { fill(layout.path(of: slice, mark)) }
        case .line:
            let points = group.compactMap { layout.point(of: $0) }
            guard let start = points.first else { return }
            var path = Path()
            path.move(to: start)
            (mark.interpolation ?? .linear).add(points, to: &path)
            context.stroke(path, with: .style(style), style: layout.lineStyle(of: mark))
            for placed in group where placed.mark.symbolView == nil {
                guard let symbol = layout.symbol(of: placed.mark), let point = layout.point(of: placed) else { continue }
                // Hollow, over the line.
                let shape = symbol.path(at: point, area: area(of: placed.mark) * 0.6, size: placed.mark.symbolSize)
                context.fill(shape, with: .style(BackgroundStyle()))
                context.stroke(shape, with: .style(layout.style(of: placed.mark)), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
            }
        case .area:
            let edges = group.compactMap { layout.edges(of: $0) }
            guard let start = edges.first, let end = edges.last else { return }
            let method = mark.interpolation ?? .linear
            var path = Path()
            path.move(to: start.1)
            method.add(edges.map(\.1), to: &path)
            path.addLine(to: end.0)
            method.add(edges.reversed().map(\.0), to: &path)
            path.closeSubpath()
            fill(path)
        }
    }

    /// A bar or a rectangle, with round corners where nothing goes on.
    private func outline(_ rect: CGRect, _ placed: PlacedMark) -> Path {
        let mark = placed.mark, radius = min(mark.cornerRadius ?? (mark.kind == .bar ? 1.5 : 0), rect.width / 2, rect.height / 2)
        guard radius > 0 else { return Path(rect) }
        guard mark.kind == .bar else { return Path(roundedRect: rect, cornerRadius: radius, style: mark.cornerStyle) }
        let start = placed.roundsStart ? radius : 0, end = placed.roundsEnd ? radius : 0
        // Which way it goes: from the first value to the second.
        let along = mark.isHorizontal ? mark.x : mark.y, scale = mark.isHorizontal ? layout.x : layout.y
        var isBackwards = false
        if case .between(let first, let second) = along, let a = scale.position(first.value), let b = scale.position(second.value) {
            isBackwards = mark.isHorizontal ? b < a : b > a
        }
        let (low, high) = isBackwards ? (end, start) : (start, end)
        let radii = mark.isHorizontal ? RectangleCornerRadii(topLeading: low, bottomLeading: low, bottomTrailing: high, topTrailing: high)
            : RectangleCornerRadii(topLeading: high, bottomLeading: low, bottomTrailing: low, topTrailing: high)
        return Path(roundedRect: rect, cornerRadii: radii, style: mark.cornerStyle)
    }
}
