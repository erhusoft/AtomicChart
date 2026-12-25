import AtomicUI
import Foundation

struct LegendOptions {
    var visibility = Visibility.automatic
    var position = AnnotationPosition.automatic
    var alignment: Alignment?
    var spacing: CGFloat?
    var view: AnyView?
}

struct AxisOptions {
    var visibility = Visibility.automatic
    var scale = AxisScaleOptions()
    var marks: [AxisMarksSpec]?
    var titles: [AxisTitle] = []
    var selectValue: ((PlotValue?) -> Void)?
    var selectRange: (((PlotValue, PlotValue)?) -> Void)?
}

/// What the modifiers around a chart say of it.
struct ChartOptions {
    var x = AxisOptions()
    var y = AxisOptions()
    var styles = VisualScale<AnyShapeStyle>()
    var symbols = VisualScale<AnyChartSymbolShape>()
    var lines = VisualScale<StrokeStyle>()
    var sizes = VisualScale<CGFloat>()
    var legend = LegendOptions()
    var plotStyle: ((ChartPlotContent) -> AnyView)?
    /// From the outermost one.
    var overlays: [(Alignment, (ChartProxy) -> AnyView)] = []
    var backgrounds: [(Alignment, (ChartProxy) -> AnyView)] = []
    var gestures: [(ChartProxy) -> AnyView] = []
    var selectAngle: ((PlotValue?) -> Void)?

    var selects: Bool {
        x.selectValue != nil || x.selectRange != nil || y.selectValue != nil || y.selectRange != nil || selectAngle != nil
    }
}

private struct ChartOptionsKey: EnvironmentKey {
    static var defaultValue: ChartOptions { ChartOptions() }
}

extension EnvironmentValues {
    var _chartOptions: ChartOptions {
        get { self[ChartOptionsKey.self] }
        set { self[ChartOptionsKey.self] = newValue }
    }
}
