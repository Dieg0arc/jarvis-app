import SwiftUI
import Charts
import JarvisCore

// MARK: - Piezas del dashboard (variante «Oscuro»): tarjetas sobrias, números grandes, gráficas finas en blanco y negro.
// Las usan el Inicio y el módulo Gastos. Solo dibujan: los números ya vienen calculados por JarvisCore (ExpenseStats).

/// Tarjeta base: gris muy oscuro con borde fino.
struct DashCard<Content: View>: View {
    var padding: CGFloat = 18
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .glass()
            .hoverLift()
    }
}

/// Un número grande con su título y una nota.
struct KPICard: View {
    let title: String
    let value: String
    /// Si viene, el número «cuenta» hasta este valor al aparecer y cada vez que cambia.
    var amount: Double? = nil
    var format: ((Double) -> String)? = nil
    let note: String
    var noteColor: Color = Theme.textDim
    /// Color del número grande (rojo cuando la cajita ya no alcanza).
    var valueColor: Color = Theme.text
    /// Tamaño del número grande (por defecto 28; 20 si es compacto). El «protagonista» de una pantalla lo hace más grande.
    var valueSize: CGFloat? = nil
    var compactValue = false
    @State private var counted = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewBuilder
    private var valueText: some View {
        if let amount, let format {
            CountingText(value: counted || reduceMotion ? amount : 0, format: format)
                .animation(reduceMotion ? nil : .easeOut(duration: 1.1), value: counted)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.8), value: amount)
        } else {
            Text(value)
        }
    }

    var body: some View {
        DashCard {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).jfont(13).foregroundStyle(Theme.textDim).lineLimit(1)
                valueText
                    .jfont(valueSize ?? (compactValue ? 20 : 28), .medium)
                    .foregroundStyle(valueColor)
                    .lineLimit(compactValue ? 2 : 1)
                    .minimumScaleFactor(0.7)
                    .fixedSize(horizontal: false, vertical: compactValue)   // el texto de 2 líneas pide su alto y no encoge la tarjeta
                Spacer(minLength: 0)
                Text(note).jfont(12).foregroundStyle(noteColor).lineLimit(2)
            }
            .onAppear {
                guard !counted else { return }
                withAnimation(.easeOut(duration: 1.1).delay(0.35)) { counted = true }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: Gráfica del mes

/// Gasto acumulado del mes contra el mes pasado, con la proyección y el presupuesto.
struct SpendChartCard: View {
    let stats: MonthStats
    let budget: Int?
    /// Rayas verticales: el día de cobro y el de corte de la tarjeta.
    var markers: [ChartMarker] = []
    /// 0 → 1: la gráfica se «dibuja» de izquierda a derecha al aparecer.
    @State private var reveal: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var hasData: Bool { stats.total > 0 }

    private var yMax: Double {
        let top = [stats.total, stats.projection, budget ?? 0].max() ?? 0
        return max(Double(top) * 1.12, 100_000)
    }

    private var xTicks: [Int] {
        var t: Set<Int> = [1, stats.dayOfMonth, stats.daysInMonth]
        if abs(15 - stats.dayOfMonth) > 3 { t.insert(15) }
        return t.sorted()
    }

    var body: some View {
        DashCard {
            VStack(alignment: .leading, spacing: 4) {
                Text("Gasto del mes, día a día").jfont(16, .medium).foregroundStyle(Theme.text)
                Text("Barras: lo de cada día · línea: lo acumulado · puntos: a dónde llega al ritmo de hoy")
                    .jfont(12).foregroundStyle(Theme.textDim).lineLimit(1)
                if hasData { chart.padding(.top, 8) } else { EmptyHint(text: "Cuando anote sus gastos aparecerá aquí cómo va el mes.\nDígame, por ejemplo: «gasté 38 mil en almuerzo».") }
            }
        }
    }

    private var chart: some View {
        Chart {
            // Lo de cada día, en barras tenues al fondo.
            ForEach(Array(stats.daily.enumerated()), id: \.offset) { i, v in
                if v > 0 {
                    BarMark(x: .value("Día", i + 1), y: .value("Pesos", v), width: .fixed(6))
                        .foregroundStyle(Color.white.opacity(0.16))
                        .cornerRadius(2)
                }
            }
            // El día de cobro y el de corte de la tarjeta.
            ForEach(markers.filter { $0.day >= 1 && $0.day <= stats.daysInMonth }, id: \.self) { m in
                RuleMark(x: .value("Día", m.day))
                    .foregroundStyle(Theme.cyan.opacity(0.55))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 4]))
                    .annotation(position: .top, alignment: .trailing, spacing: 2) {
                        Text(m.label).font(.system(size: 11)).foregroundStyle(Theme.cyan)
                    }
            }
            if stats.dayOfMonth < stats.daysInMonth {
                LineMark(x: .value("Día", stats.dayOfMonth), y: .value("Pesos", stats.total), series: .value("Serie", "proyeccion"))
                    .foregroundStyle(Theme.red)
                    .lineStyle(StrokeStyle(lineWidth: 1.8, lineCap: .round, dash: [1.5, 5]))
                LineMark(x: .value("Día", stats.daysInMonth), y: .value("Pesos", stats.projection), series: .value("Serie", "proyeccion"))
                    .foregroundStyle(Theme.red)
                    .lineStyle(StrokeStyle(lineWidth: 1.8, lineCap: .round, dash: [1.5, 5]))
            }
            ForEach(Array(stats.cumulative.enumerated()), id: \.offset) { i, v in
                AreaMark(x: .value("Día", i + 1), y: .value("Pesos", v), series: .value("Serie", "area"))
                    .foregroundStyle(Theme.ink.opacity(0.07))
                    .interpolationMethod(.monotone)
                LineMark(x: .value("Día", i + 1), y: .value("Pesos", v), series: .value("Serie", "mes"))
                    .foregroundStyle(Theme.ink)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineJoin: .round))
                    .interpolationMethod(.monotone)
            }
            PointMark(x: .value("Día", stats.dayOfMonth), y: .value("Pesos", stats.total))
                .foregroundStyle(Theme.ink)
                .symbolSize(60)
            if let b = budget, b > 0 {
                RuleMark(y: .value("Presupuesto", b))
                    .foregroundStyle(Theme.red.opacity(0.55))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [6, 5]))
                    .annotation(position: .top, alignment: .leading, spacing: 2) {
                        Text("Presupuesto \(Pesos.short(b))").font(.system(size: 11)).foregroundStyle(Theme.red)
                    }
            }
        }
        .chartXScale(domain: 1...max(2, stats.daysInMonth))
        .chartYScale(domain: 0...yMax)
        .chartXAxis {
            AxisMarks(values: xTicks) { v in
                AxisValueLabel {
                    if let d = v.as(Int.self) {
                        Text(d == stats.dayOfMonth ? "hoy" : "día \(d)")
                            .font(.system(size: 11)).foregroundStyle(d == stats.dayOfMonth ? Theme.text : Theme.textDim)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { v in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 4])).foregroundStyle(Theme.stroke)
                AxisValueLabel {
                    if let n = v.as(Int.self) { Text(Pesos.short(n)).font(.system(size: 11)).foregroundStyle(Theme.textDim) }
                }
            }
        }
        .mask(alignment: .leading) {
            GeometryReader { g in Rectangle().frame(width: g.size.width * reveal) }
        }
        .onAppear {
            guard reveal == 0 else { return }
            if reduceMotion { reveal = 1 } else { withAnimation(.easeInOut(duration: 1.3).delay(0.5)) { reveal = 1 } }
        }
        .accessibilityLabel("Gasto acumulado del mes: \(Pesos.format(stats.total)) hasta hoy, proyección \(Pesos.format(stats.projection))")
    }
}

// MARK: Categorías

struct CategoryCard: View {
    let stats: MonthStats
    /// Las barras crecen desde cero, una tras otra, al aparecer.
    @State private var grown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        DashCard {
            VStack(alignment: .leading, spacing: 4) {
                Text("Por categoría").jfont(16, .medium).foregroundStyle(Theme.text)
                Text(stats.total > 0 ? "de \(Pesos.format(stats.total)) este mes" : "este mes").jfont(12).foregroundStyle(Theme.textDim)
                if stats.categories.isEmpty {
                    EmptyHint(text: "Aún no hay gastos este mes.")
                } else {
                    let top = Double(stats.categories.first?.total ?? 1)
                    VStack(spacing: 0) {
                        ForEach(Array(stats.categories.prefix(6).enumerated()), id: \.element.name) { i, c in
                            HStack(spacing: 10) {
                                Text(c.name).jfont(13).foregroundStyle(Theme.text).frame(width: 96, alignment: .leading).lineLimit(1)
                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Theme.surfaceSoft)
                                        Capsule().fill(i == 0 ? Theme.ink : Color.white.opacity(0.28))
                                            .frame(width: grown || reduceMotion ? max(4, geo.size.width * Double(c.total) / top) : 4)
                                            .animation(reduceMotion ? nil : .spring(response: 0.75, dampingFraction: 0.85).delay(0.35 + Double(i) * 0.08), value: grown)
                                    }
                                }
                                .frame(height: 6)
                                Text(Pesos.format(c.total)).jfont(12).foregroundStyle(Theme.textDim).frame(width: 78, alignment: .trailing).lineLimit(1)
                            }
                            .frame(height: 30)
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .padding(.top, 8)
                    .onAppear { grown = true }
                }
            }
        }
    }
}

struct EmptyHint: View {
    let text: String
    var body: some View {
        Text(text)
            .jfont(13)
            .foregroundStyle(Theme.textDim)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .padding(.top, 8)
    }
}
