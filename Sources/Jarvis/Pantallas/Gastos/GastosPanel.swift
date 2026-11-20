import SwiftUI
import Charts
import JarvisCore

/// Módulo Gastos: el mes completo en detalle. Los gastos se anotan hablando o escribiéndole a Jarvis
/// («gasté 38 mil en almuerzo» → tarjeta → Confirmar); aquí solo se miran.
struct GastosPanel: View {
    @ObservedObject var model: AppModel
    @Environment(\.uiScale) private var uiScale

    private static let monthName: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "LLLL 'de' yyyy"
        return f
    }()

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { _ in
            let now = Clock.now
            let book = model.gastos.book
            let stats = ExpenseStats.month(book.gastos, now: now)
            let days = ExpenseStats.lastDays(14, book.gastos, now: now)
            VStack(alignment: .leading, spacing: 14) {
                header(now: now, book: book)
                    .staggered(0)
                kpis(stats, budget: book.presupuesto)
                    .frame(height: 104 * uiScale)
                    .staggered(1)
                HStack(spacing: 16) {
                    SpendChartCard(stats: stats, budget: book.presupuesto)
                    CategoryCard(stats: stats)
                        .frame(width: 280 * uiScale)
                }
                .frame(maxHeight: .infinity)
                .staggered(2)
                HStack(spacing: 16) {
                    MovementsCard(gastos: book.gastos)
                    LastDaysCard(days: days)
                        .frame(width: 280 * uiScale)
                    insightsCard(book: book, now: now)
                        .frame(width: 280 * uiScale)
                }
                .frame(height: 300 * uiScale)
                .staggered(3)
            }
        }
    }

    private func header(now: Date, book: GastoBook) -> some View {
        let m = Self.monthName.string(from: now)
        return VStack(alignment: .leading, spacing: 4) {
            Text("Gastos").jfont(34, .medium).foregroundStyle(Theme.text)
            Text("\(m.prefix(1).uppercased() + m.dropFirst()) · anote hablando o escribiendo: «gasté 38 mil en almuerzo»")
                .jfont(14).foregroundStyle(Theme.textDim)
            // Tu plata de un vistazo (lo que anotaste desde tus capturas): ahorro, deuda de la tarjeta y cupo.
            let plata = model.dinero.book
            if !plata.isEmpty {
                let peso: (Double) -> String = { Pesos.format(Int($0.rounded())) }
                let libre = model.disponible
                let partes = [libre.map { $0.disponible > 0 ? "Disponible \(peso($0.disponible))" + ($0.porDia.map { " · máx. \(peso($0)) hoy" } ?? "") : "Sin plata disponible" },
                              plata.cajitas.isEmpty ? nil : "En cajitas \(peso(plata.ahorrado))",
                              plata.tarjeta.map { "Debe \(peso($0.deuda)) en la tarjeta" },
                              plata.tarjeta?.cupo.map { "Cupo \(peso($0))" }].compactMap { $0 }
                Text(partes.joined(separator: " · ")).jfont(13, .medium).foregroundStyle(Theme.cyan.opacity(0.85))
            }
        }
    }

    private func kpis(_ s: MonthStats, budget: Int?) -> some View {
        let pesos: (Double) -> String = { Pesos.format(Int($0)) }
        var projNote = "a este ritmo, al cierre del mes"
        var projColor = Theme.textDim
        if let b = budget, b > 0 {
            projNote = s.projection > b ? "\(Pesos.format(s.projection - b)) sobre su presupuesto" : "dentro de su presupuesto de \(Pesos.format(b))"
            projColor = s.projection > b ? Theme.red : Theme.green
        }
        return HStack(spacing: 16) {
            KPICard(title: "Gastado este mes", value: Pesos.format(s.total), amount: Double(s.total), format: pesos,
                    note: s.count == 1 ? "1 movimiento" : "\(s.count) movimientos")
            KPICard(title: "Gasto de hoy", value: Pesos.format(s.today), amount: Double(s.today), format: pesos,
                    note: s.count > 0 ? "promedio diario \(Pesos.format(s.average))" : "nada anotado todavía")
            KPICard(title: "Proyección del mes", value: s.count > 0 ? Pesos.format(s.projection) : "—",
                    amount: s.count > 0 ? Double(s.projection) : nil, format: pesos, note: projNote, noteColor: projColor)
            if let cap = s.dailyCap(budget: budget) {
                KPICard(title: "Tope diario desde mañana", value: Pesos.format(cap), note: "para no pasar de \(Pesos.format(budget ?? 0))")
            } else {
                KPICard(title: "Presupuesto mensual", value: budget.map(Pesos.format) ?? "Sin definir",
                        note: budget == nil ? "dígame «mi presupuesto es 1.800.000»" : "ya terminó el mes")
            }
        }
    }

    private func insightsCard(book: GastoBook, now: Date) -> some View {
        DashCard(padding: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Jarvis dice").jfont(16, .medium).foregroundStyle(Theme.text)
                ForEach(Array(ExpenseInsights.lines(book: book, now: now).enumerated()), id: \.offset) { i, line in
                    Text(line)
                        .jfont(13)
                        .foregroundStyle(Theme.text.opacity(0.9))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, 6)
                        .overlay(alignment: .top) { if i > 0 { Rectangle().fill(Theme.stroke).frame(height: 1) } }
                }
                Spacer(minLength: 0)
            }
        }
    }
}

/// Barras de los últimos 14 días; hoy en blanco.
struct LastDaysCard: View {
    let days: [Int]
    /// Las barras «suben» de izquierda a derecha al aparecer.
    @State private var reveal: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        DashCard {
            VStack(alignment: .leading, spacing: 4) {
                Text("Últimos 14 días").jfont(16, .medium).foregroundStyle(Theme.text)
                if let peak = days.max(), peak > 0 {
                    Text("día más alto: \(Pesos.format(peak))").jfont(12).foregroundStyle(Theme.textDim)
                    Chart {
                        ForEach(Array(days.enumerated()), id: \.offset) { i, v in
                            BarMark(x: .value("Día", i), y: .value("Pesos", v))
                                .foregroundStyle(i == days.count - 1 ? Theme.ink : Color.white.opacity(0.28))
                                .cornerRadius(3)
                        }
                    }
                    .chartXAxis(.hidden)
                    .chartYAxis {
                        AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { v in
                            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 4])).foregroundStyle(Theme.stroke)
                            AxisValueLabel {
                                if let n = v.as(Int.self) { Text(Pesos.short(n)).font(.system(size: 11)).foregroundStyle(Theme.textDim) }
                            }
                        }
                    }
                    .padding(.top, 8)
                    .mask(alignment: .leading) {
                        GeometryReader { g in Rectangle().frame(width: g.size.width * reveal) }
                    }
                    .onAppear {
                        guard reveal == 0 else { return }
                        if reduceMotion { reveal = 1 } else { withAnimation(.easeInOut(duration: 1.0).delay(0.55)) { reveal = 1 } }
                    }
                    .accessibilityLabel("Gasto de cada uno de los últimos 14 días; el más alto fue \(Pesos.format(peak))")
                } else {
                    EmptyHint(text: "Sin movimientos en los últimos 14 días.")
                }
            }
        }
    }
}
