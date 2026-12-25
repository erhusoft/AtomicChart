import AtomicUI
import Foundation

/// A view that shows data as marks between axes (`Charts.Chart`).
public struct Chart<Content: ChartContent>: View {
    let content: Content
    @Environment(\._chartOptions) private var options

    public init(@ChartContentBuilder content: () -> Content) { self.content = content() }

    public init<Data: RandomAccessCollection, C: ChartContent>(
        _ data: Data, @ChartContentBuilder content: @escaping (Data.Element) -> C
    ) where Content == ForEach<Data, Data.Element.ID, C>, Data.Element: Identifiable {
        self.content = ForEach(data, content: content)
    }

    public init<Data: RandomAccessCollection, ID: Hashable, C: ChartContent>(
        _ data: Data, id: KeyPath<Data.Element, ID>, @ChartContentBuilder content: @escaping (Data.Element) -> C
    ) where Content == ForEach<Data, ID, C> {
        self.content = ForEach(data, id: id, content: content)
    }

    public var body: some View {
        var marks = _ChartMarks()
        Content._collect(content, into: &marks)
        return ChartBody(marks: marks.items, options: options).environment(\._chartOptions, ChartOptions())
    }
}

private struct ChartBody: View {
    let marks: [Mark]
    let options: ChartOptions
    @Environment(\.textMeasurer) private var measurer
    @Environment(\.displayScale) private var displayScale
    @Environment(\.locale) private var locale
    @State private var sizes: [String: CGSize] = [:]

    var body: some View {
        GeometryReader { geometry in
            let layout = ChartLayout(marks, options: options, size: geometry.size, locale: locale, sizes: sizes) {
                $0.sizeThatFits(proposal: .unspecified, measurer: measurer, scale: displayScale)
            }
            let proxy = ChartProxy(layout: layout)
            ZStack(alignment: .topLeading) {
                ForEach(options.backgrounds.indices.reversed(), id: \.self) { layer(options.backgrounds[$0], proxy, layout) }
                plot(layout)
                ForEach(layout.labels.indices, id: \.self) { LabelView(label: layout.labels[$0]) }
                ForEach(layout.titles.indices, id: \.self) { LabelView(label: layout.titles[$0]) }
                if let legend = layout.legend { LegendView(legend: legend).offset(x: legend.origin.x, y: legend.origin.y) }
                if options.selects { SelectionLayer(proxy: proxy).frame(width: layout.plot.width, height: layout.plot.height).offset(x: layout.plot.minX, y: layout.plot.minY) }
                ForEach(options.gestures.indices, id: \.self) {
                    options.gestures[$0](proxy).frame(width: layout.plot.width, height: layout.plot.height).offset(x: layout.plot.minX, y: layout.plot.minY)
                }
                ForEach(options.overlays.indices.reversed(), id: \.self) { layer(options.overlays[$0], proxy, layout) }
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
        }
        .onPreferenceChange(SizesKey.self) { if $0 != sizes { sizes = $0 } }
    }

    private func plot(_ layout: ChartLayout) -> some View {
        let content = ChartPlotContent(layout: layout)
        return (options.plotStyle?(content) ?? AnyView(content)).offset(x: layout.plot.minX, y: layout.plot.minY)
    }

    private func layer(_ layer: (Alignment, (ChartProxy) -> AnyView), _ proxy: ChartProxy, _ layout: ChartLayout) -> some View {
        layer.1(proxy).frame(width: layout.size.width, height: layout.size.height, alignment: layer.0)
    }
}

/// A label by the point it is held from.
private struct LabelView: View {
    let label: PlacedLabel
    var body: some View {
        label.view.fixedSize().measured(label.name).rotationEffect(.degrees(label.angle)).frame(width: 0, height: 0, alignment: label.anchor)
            .offset(x: label.point.x, y: label.point.y)
    }
}

/// Tells the bindings the value under the pointer, and the range it is dragged over, as the Mac does.
private struct SelectionLayer: View {
    let proxy: ChartProxy

    var body: some View {
        let options = proxy.layout.options
        let hovers = options.x.selectValue != nil || options.y.selectValue != nil || options.selectAngle != nil
        let drags = options.x.selectRange != nil || options.y.selectRange != nil
        Color.clear.contentShape(Rectangle())
            .onContinuousHover { phase in
                guard hovers else { return }
                switch phase {
                case .active(let point):
                    proxy.selectXValue(at: point.x)
                    proxy.selectYValue(at: point.y)
                    if options.selectAngle != nil { proxy.selectAngleValue(at: proxy.angle(at: point)) }
                case .ended:
                    options.x.selectValue?(nil)
                    options.y.selectValue?(nil)
                    options.selectAngle?(nil)
                }
            }
            .gesture(
                DragGesture(minimumDistance: 10)
                    .onChanged { drag in
                        proxy.selectXRange(from: drag.startLocation.x, to: drag.location.x)
                        proxy.selectYRange(from: drag.startLocation.y, to: drag.location.y)
                    }
                    .onEnded { _ in
                        options.x.selectRange?(nil)
                        options.y.selectRange?(nil)
                    },
                including: drags ? .all : .subviews)
    }
}

/// The plot of a chart: its lines and marks (`Charts.ChartPlotContent`).
public struct ChartPlotContent: View {
    let layout: ChartLayout

    public var body: some View {
        // What is drawn may go out of the plot: thick lines, symbols, the ticks of the axes.
        let room = 60.0, layout = layout, painter = MarkPainter(layout: layout)
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in
                context.translateBy(x: room, y: room)
                painter.draw(in: &context)
            }
            .frame(width: layout.plot.width + 2 * room, height: layout.plot.height + 2 * room)
            .offset(x: -room, y: -room)
            .allowsHitTesting(false)
            ForEach(painter.symbolViews.indices, id: \.self) { index in
                painter.symbolViews[index].view.fixedSize().frame(width: 0, height: 0).offset(x: painter.symbolViews[index].point.x, y: painter.symbolViews[index].point.y)
            }
            ForEach(painter.annotations.indices, id: \.self) { index in AnnotationView(placed: painter.annotations[index]) }
        }
        .frame(width: layout.plot.width, height: layout.plot.height, alignment: .topLeading)
    }
}

struct PlacedAnnotation {
    var annotation: Annotation
    var target: CGRect
    /// What its size is told by, if it isn't known.
    var name: String?
}

/// A view beside the rectangle of a mark.
private struct AnnotationView: View {
    let placed: PlacedAnnotation

    var body: some View {
        let rect = placed.target, position = placed.annotation.position, alignment = placed.annotation.alignment
        let gap = placed.annotation.spacing ?? CGFloat(ChartLayout.gap)
        let x: CGFloat, y: CGFloat, across: HorizontalAlignment, down: VerticalAlignment
        if position.isBefore { (x, across) = (rect.minX - gap, .trailing) }
        else if position.isAfter { (x, across) = (rect.maxX + gap, .leading) }
        else if alignment.horizontal == .leading { (x, across) = (rect.minX, .leading) }
        else if alignment.horizontal == .trailing { (x, across) = (rect.maxX, .trailing) }
        else { (x, across) = (rect.midX, .center) }
        if position.isAbove { (y, down) = (rect.minY - gap, .bottom) }
        else if position.isBelow { (y, down) = (rect.maxY + gap, .top) }
        else if alignment.vertical == .top { (y, down) = (rect.minY, .top) }
        else if alignment.vertical == .bottom { (y, down) = (rect.maxY, .bottom) }
        else { (y, down) = (rect.midY, .center) }
        return placed.annotation.content(AnnotationContext(targetSize: rect.size)).fixedSize().measured(placed.name)
            .frame(width: 0, height: 0, alignment: Alignment(horizontal: across, vertical: down)).offset(x: x, y: y)
    }
}
