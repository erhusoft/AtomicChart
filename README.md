# AtomicChart

Capa de visualización de datos y gráficas del **Atomic SDK**, con una API compatible con **Swift Charts** para `AtomicUI`.

Su función es construir gráficas declarativas sobre `AtomicCore` y `AtomicUI` (macOS y Windows).

## De qué se encarga
- **Gráficas y marcas:** `Chart`, `LineMark`, `BarMark`, `PointMark`, `AreaMark`, `RuleMark`, `RectangleMark` y `SectorMark`.
- **Interacción y diseño:** escalas, ejes, leyendas, `ChartProxy` y selección.
- **Dependencias locales:** requiere `AtomicCore` y `AtomicUI` en carpetas vecinas al proyecto.
- **Pendiente:** gráficas en 3D, gráficas con *scroll* y gráficos vectorizados (*vectorized plots*).

## Ejemplo rápido

```swift
import AtomicChart
import AtomicUI

Chart(sales) { sale in
    BarMark(x: .value("Month", sale.month), y: .value("Total", sale.total))
        .foregroundStyle(by: .value("Shop", sale.shop))
}
