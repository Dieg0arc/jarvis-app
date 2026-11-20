import SwiftUI
import JarvisCore

// MARK: - Inicio (variante «Oscuro · neurona híbrida»)
//
// La neurona vive aparte (NeuronCard, fija a la izquierda en todas las pantallas). Aquí va tu día en números:
// saludo, gasto del mes y de hoy, tareas y agenda; la gráfica del mes, las categorías y lo que Jarvis nota.
// Todo sale de datos reales (tareas, agenda, gastos.json); sin datos, cada tarjeta explica cómo empezar.
// Las tarjetas entran en cascada y los números cuentan hasta su valor.

struct HomeView: View {
    @ObservedObject var model: AppModel
    @Binding var module: Module
    @Environment(\.uiScale) private var uiScale

    private static let longDay: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "EEEE d 'de' MMMM"
        return f
    }()
    private static let monthName: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "LLLL"
        return f
    }()
    private static let weekday: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "EEE"
        return f
    }()

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { _ in
            let now = Clock.now
            let book = model.gastos.book
            let stats = ExpenseStats.month(book.gastos, now: now)
            VStack(alignment: .leading, spacing: 14) {
                header(now)
                    .staggered(0)
                kpiRow(stats, now: now)
                    .frame(height: 104 * uiScale)
                    .staggered(1)
                HStack(spacing: 16) {
                    SpendChartCard(stats: stats, budget: book.presupuesto)
                    CategoryCard(stats: stats)
                        .frame(width: 280 * uiScale)
                }
                .frame(maxHeight: .infinity)
                .staggered(2)
                bottomRow(book: book, now: now)
                    .frame(height: 176 * uiScale)
                    .staggered(3)
            }
        }
    }

    // MARK: Encabezado

    private func header(_ now: Date) -> some View {
        let hour = Calendar.current.component(.hour, from: now)
        let greeting = hour >= 5 && hour < 12 ? "Buenos días" : (hour >= 12 && hour < 20 ? "Buenas tardes" : "Buenas noches")
        let day = Self.longDay.string(from: now)
        return VStack(alignment: .leading, spacing: 4) {
            Text("\(greeting), señor").jfont(30, .medium).foregroundStyle(Theme.text)
            Text("\(day.prefix(1).uppercased() + day.dropFirst()) · así va su mes").jfont(14).foregroundStyle(Theme.textDim)
        }
    }

    // MARK: Tarjetas de números

    private func kpiRow(_ stats: MonthStats, now: Date) -> some View {
        let month = Self.monthName.string(from: now)
        let pending = model.tasks.tasks.filter { !$0.done }.count
        let t = HomeSummary.tasks(model.tasks.tasks)
        let a = HomeSummary.agenda(model.calendar)
        let overdue = HomeSummary.overdueCount(model.tasks.tasks)

        var change = "Aún sin gastos"
        var changeColor = Theme.textDim
        if stats.count > 0 { change = "Sin mes pasado para comparar" }
        if let ch = stats.changeVsPrev {
            let pct = Int((abs(ch) * 100).rounded())
            change = pct == 0 ? "Igual que el mes pasado" : "\(ch > 0 ? "↑" : "↓") \(pct) % vs el mes pasado"
            changeColor = ch > 0 ? Theme.red : Theme.green
        }
        let pesos: (Double) -> String = { Pesos.format(Int($0)) }

        return HStack(spacing: 16) {
            Button { withAnimation(.smooth(duration: 0.4)) { module = .gastos } } label: {
                KPICard(title: "Gastado en \(month)", value: Pesos.format(stats.total), amount: Double(stats.total), format: pesos, note: change, noteColor: changeColor)
            }
            .buttonStyle(.plain)
            .help("Ver Gastos")
            KPICard(title: "Gasto de hoy", value: Pesos.format(stats.today), amount: Double(stats.today), format: pesos,
                    note: stats.count > 0 ? "promedio diario \(Pesos.format(stats.average))" : "nada anotado hoy")
            Button { withAnimation(.smooth(duration: 0.4)) { module = .tasks } } label: {
                KPICard(title: "Tareas pendientes", value: "\(pending)", amount: Double(pending), format: { "\(Int($0))" },
                        note: t.detail, noteColor: overdue > 0 ? Theme.red : Theme.textDim)
            }
            .buttonStyle(.plain)
            Button { withAnimation(.smooth(duration: 0.4)) { module = .agenda } } label: {
                KPICard(title: "Agenda", value: a.headline, note: a.detail, compactValue: true)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: Fila de abajo

    private func bottomRow(book: GastoBook, now: Date) -> some View {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        let pending = model.tasks.tasks.filter { !$0.done }
            .sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }
            .prefix(3)
        let events = model.calendar.events.filter { !$0.allDay && $0.end > now }.sorted { $0.start < $1.start }.prefix(3)

        return HStack(spacing: 16) {
            DashCard(padding: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    linkTitle("Tareas", to: .tasks)
                    if pending.isEmpty { EmptyHint(text: "Todo al día, señor.") }
                    ForEach(Array(pending), id: \.id) { task in
                        let late = task.due.map { cal.startOfDay(for: $0) < today } ?? false
                        row(dot: late ? Theme.red : Theme.textDim, text: task.title, trailing: dueText(task.due, today: today), trailingColor: late ? Theme.red : Theme.textDim)
                    }
                    Spacer(minLength: 0)
                }
            }
            DashCard(padding: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    linkTitle("Agenda de hoy", to: .agenda)
                    if events.isEmpty { EmptyHint(text: model.calendar.access == .granted ? "Nada más hoy." : "Sin acceso al calendario.") }
                    ForEach(Array(events), id: \.id) { e in
                        row(dot: Theme.violet, text: e.title, trailing: clockText(e.start), trailingColor: Theme.textDim)
                    }
                    Spacer(minLength: 0)
                }
            }
            DashCard(padding: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Jarvis dice").jfont(16, .medium).foregroundStyle(Theme.text)
                    ForEach(Array(ExpenseInsights.lines(book: book, now: now).enumerated()), id: \.offset) { i, line in
                        Text(line)
                            .jfont(13)
                            .foregroundStyle(Theme.text.opacity(0.9))
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.vertical, 5)
                            .overlay(alignment: .top) { if i > 0 { Rectangle().fill(Theme.stroke).frame(height: 1) } }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func linkTitle(_ title: String, to m: Module) -> some View {
        Button { withAnimation(.smooth(duration: 0.4)) { module = m } } label: {
            HStack {
                Text(title).jfont(16, .medium).foregroundStyle(Theme.text)
                Spacer()
                Image(systemName: "chevron.right").jfont(11, .semibold).foregroundStyle(Theme.textDim)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title), abrir")
    }

    private func row(dot: Color, text: String, trailing: String, trailingColor: Color) -> some View {
        HStack(spacing: 10) {
            Circle().stroke(dot, lineWidth: 1.5).frame(width: 12, height: 12)
            Text(text).jfont(13).foregroundStyle(Theme.text).lineLimit(1)
            Spacer(minLength: 6)
            Text(trailing).jfont(12).foregroundStyle(trailingColor)
        }
        .frame(height: 30)
        .accessibilityElement(children: .combine)
    }

    private func dueText(_ due: Date?, today: Date) -> String {
        guard let due else { return "" }
        let d = Calendar.current.startOfDay(for: due)
        if d < today { return "vencida" }
        if d == today { return "hoy" }
        return Self.weekday.string(from: due)
    }
}
