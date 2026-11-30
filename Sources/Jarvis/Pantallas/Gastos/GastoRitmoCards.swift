import SwiftUI
import Charts
import JarvisCore

// MARK: - Las tres tarjetas de «en qué se va»: ritmo de los últimos 14 días, reparto por categoría y movimientos por día.
// Solo dibujan: los números salen de `MonthStats` y `Gasto` (JarvisCore). Nada se escribe desde aquí.

/// Un color por categoría (distintos de los de las cajitas, para no confundirlos).
enum CategoryPalette {
    static func color(_ name: String) -> Color {
        let n = name.lowercased()
        // Ocho categorías en UNA sola gama de Luz (siempre con su nombre al lado; el color nunca es lo único que las distingue).
        if n.contains("comida") { return Theme.ramp[0] }
        if n.contains("otros") { return Theme.ramp[1] }
        if n.contains("suscrip") { return Theme.ramp[2] }
        if n.contains("mercado") { return Theme.ramp[3] }
        if n.contains("transporte") { return Theme.ramp[4] }
        if n.contains("ocio") { return Theme.ramp[5] }
        if n.contains("salud") { return Theme.ramp[6] }
        if n.contains("universidad") { return Theme.ramp[6] }
        return Color(hex: 0x8F98A8)
    }
}

// MARK: Ritmo de los últimos 14 días

struct RhythmCard: View {
    let days: [Int]
    let now: Date
    private static let amber = Theme.red
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var reveal: CGFloat = 0

    private static let weekday: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "EEEEE"
        return f
    }()

    private func letter(_ i: Int) -> String {
        let d = Calendar.current.date(byAdding: .day, value: i - (days.count - 1), to: now) ?? now
        return Self.weekday.string(from: d).uppercased()
    }

    private func stat(_ title: String, _ value: Int, color: Color = Theme.text) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).jfont(11).foregroundStyle(Theme.textDim)
            Text(Pesos.format(value)).jfont(16, .medium).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.7)
        }
    }

    var body: some View {
        let total = days.reduce(0, +)
        let avg = days.isEmpty ? 0 : total / days.count
        let peak = days.max() ?? 0
        let today = days.last ?? 0
        DashCard {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Últimos 14 días").jfont(16, .medium).foregroundStyle(Theme.text)
                    Text("En color, los días sobre el promedio").jfont(12).foregroundStyle(Theme.textDim).lineLimit(1)
                }
                if peak > 0 {
                    HStack(alignment: .top, spacing: 18) {
                        stat("Hoy", today)
                        stat("Promedio", avg, color: Theme.cyan)
                        stat("Día más alto", peak, color: Self.amber)
                    }
                    Chart {
                        ForEach(Array(days.enumerated()), id: \.offset) { i, v in
                            BarMark(x: .value("Día", i), y: .value("Pesos", v))
                                .foregroundStyle(i == days.count - 1 ? Theme.ink : (v > avg ? Self.amber : Color.white.opacity(0.26)))
                                .cornerRadius(3)
                        }
                        RuleMark(y: .value("Promedio", avg))
                            .foregroundStyle(Theme.cyan.opacity(0.7))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    }
                    .chartYScale(domain: 0...max(Double(peak) * 1.12, 1))
                    .chartYAxis(.hidden)
                    .chartXAxis {
                        AxisMarks(values: Array(0..<days.count)) { v in
                            AxisValueLabel {
                                if let i = v.as(Int.self) {
                                    Text(letter(i)).font(.system(size: 10)).foregroundStyle(i == days.count - 1 ? Theme.text : Theme.textDim)
                                }
                            }
                        }
                    }
                    .mask(alignment: .leading) { GeometryReader { g in Rectangle().frame(width: g.size.width * reveal) } }
                    .onAppear {
                        guard reveal == 0 else { return }
                        if reduceMotion { reveal = 1 } else { withAnimation(.easeInOut(duration: 0.9).delay(0.4)) { reveal = 1 } }
                    }
                    .accessibilityLabel("Gasto de cada uno de los últimos 14 días; promedio \(Pesos.format(avg)), el más alto \(Pesos.format(peak))")
                } else {
                    EmptyHint(text: "Sin movimientos en los últimos 14 días.")
                }
            }
        }
    }
}

// MARK: Reparto por categoría

struct CategoryShareCard: View {
    let stats: MonthStats
    @State private var grown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let rows = Array(stats.categories.prefix(6).enumerated())
        let shown = max(rows.reduce(0) { $0 + $1.element.total }, 1)
        DashCard {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Por categoría").jfont(16, .medium).foregroundStyle(Theme.text)
                    Text(stats.total > 0 ? "de \(Pesos.format(stats.total)) este mes" : "este mes").jfont(12).foregroundStyle(Theme.textDim)
                }
                if rows.isEmpty {
                    EmptyHint(text: "Aún no hay gastos este mes.")
                } else {
                    // El reparto de un vistazo: un tramo por categoría.
                    GeometryReader { geo in
                        let gap: CGFloat = 3
                        let usable = geo.size.width - gap * CGFloat(max(rows.count - 1, 0))
                        HStack(spacing: gap) {
                            ForEach(rows, id: \.offset) { i, c in
                                Capsule().fill(CategoryPalette.color(c.name))
                                    .frame(width: grown || reduceMotion ? max(6, usable * CGFloat(c.total) / CGFloat(shown)) : 6)
                                    .animation(reduceMotion ? nil : .spring(response: 0.75, dampingFraction: 0.85).delay(0.3 + Double(i) * 0.06), value: grown)
                            }
                        }
                    }
                    .frame(height: 10)
                    .accessibilityHidden(true)
                    VStack(spacing: 0) {
                        ForEach(rows, id: \.offset) { i, c in
                            let pct = stats.total > 0 ? Int((Double(c.total) / Double(stats.total) * 100).rounded()) : 0
                            HStack(spacing: 8) {
                                Circle().fill(CategoryPalette.color(c.name)).frame(width: 8, height: 8)
                                Text(c.name).jfont(13, i == 0 ? .medium : .regular).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.85)
                                Spacer(minLength: 6)
                                Text("\(pct) %").jfont(12).foregroundStyle(Theme.textDim).frame(width: 34, alignment: .trailing)
                                Text(Pesos.format(c.total)).jfont(13, .medium).foregroundStyle(Theme.text)
                                    .frame(width: 72, alignment: .trailing).lineLimit(1).minimumScaleFactor(0.75)
                            }
                            .frame(minHeight: 30, maxHeight: .infinity)
                            .overlay(alignment: .top) { if i > 0 { Rectangle().fill(Theme.stroke).frame(height: 1) } }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
            .onAppear { grown = true }
        }
    }
}

// MARK: Movimientos por día

struct ActivityCard: View {
    let gastos: [Gasto]
    let now: Date
    /// Cuántos movimientos recientes se muestran en total.
    var limit = 5

    private static let dayFmt: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "EEE d MMM"
        return f
    }()

    private struct DayGroup: Identifiable {
        let day: Date
        let total: Int
        let items: [Gasto]
        var id: Date { day }
    }

    private var groups: [DayGroup] {
        let cal = Calendar.current
        let byDay = Dictionary(grouping: gastos) { cal.startOfDay(for: $0.diaReal) }
        var out: [DayGroup] = []
        var shown = 0
        for day in byDay.keys.sorted(by: >) where shown < limit {
            let all = (byDay[day] ?? []).sorted { $0.fecha > $1.fecha }
            let take = Array(all.prefix(limit - shown))
            out.append(DayGroup(day: day, total: all.reduce(0) { $0 + $1.monto }, items: take))
            shown += take.count
        }
        return out
    }

    private func label(_ day: Date) -> String {
        let cal = Calendar.current
        if cal.isDate(day, inSameDayAs: now) { return "Hoy" }
        if let y = cal.date(byAdding: .day, value: -1, to: now), cal.isDate(day, inSameDayAs: y) { return "Ayer" }
        return Self.dayFmt.string(from: day)
    }

    var body: some View {
        DashCard {
            VStack(alignment: .leading, spacing: 4) {
                Text("Últimos movimientos").jfont(16, .medium).foregroundStyle(Theme.text)
                if gastos.isEmpty {
                    EmptyHint(text: "Todavía no hay movimientos.")
                } else {
                    VStack(spacing: 0) {
                        ForEach(groups) { g in
                            HStack {
                                Text(label(g.day).uppercased()).tracking(0.8).jfont(11, .medium).foregroundStyle(Theme.textDim)
                                Spacer(minLength: 8)
                                Text("\(Pesos.format(g.total)) en el día").jfont(11).foregroundStyle(Theme.textDim)
                            }
                            .padding(.top, 12).padding(.bottom, 4)
                            ForEach(g.items) { item in
                                HStack(spacing: 12) {
                                    Circle().fill(CategoryPalette.color(item.categoria)).frame(width: 8, height: 8)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(ExpenseNote.display(item.nota, category: item.categoria)).jfont(14).foregroundStyle(Theme.text).lineLimit(1)
                                        Text(item.categoria).jfont(11).foregroundStyle(Theme.textDim)
                                    }
                                    Spacer(minLength: 8)
                                    Text(Pesos.format(item.monto)).jfont(14, .medium).foregroundStyle(Theme.text)
                                }
                                .frame(height: 40)
                                .overlay(alignment: .top) { Rectangle().fill(Theme.stroke).frame(height: 1) }
                                .accessibilityElement(children: .combine)
                            }
                        }
                    }
                    .padding(.top, 2)
                    Spacer(minLength: 0)
                }
            }
        }
    }
}
