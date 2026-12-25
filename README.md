# AtomicChart

Charts for AtomicUI with the names of Swift Charts: `Chart`, `LineMark`, `BarMark`, `PointMark`, `AreaMark`, `RuleMark`,
`RectangleMark`, `SectorMark`, their scales, axes, legends, `ChartProxy` and selection.

```swift
import AtomicChart
import AtomicUI

Chart(sales) { sale in
    BarMark(x: .value("Month", sale.month), y: .value("Total", sale.total))
        .foregroundStyle(by: .value("Shop", sale.shop))
}
```

It needs AtomicCore and AtomicUI in folders beside this one. Charts in 3D, scrolling charts and the vectorized plots are
not there yet.
