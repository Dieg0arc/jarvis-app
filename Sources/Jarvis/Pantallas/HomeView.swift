import SwiftUI
import Charts
import JarvisCore

// MARK: - Inicio: una sola cosa a la vez (mockups aprobados por Diego, 30-nov-2026)
//
// Tres bloques y nada más: 1) lo siguiente (la tarjeta grande: tarea o evento más próximo, con «Empezar pomodoro» si es una tarea),
// 2) tu día en dos listas tranquilas (Hoy y Tareas, tres filas cada una, sin cajas) y 3) una sola línea con la plata.
// El gráfico del mes, la tarjeta de crédito y las categorías viven en Gastos; aquí no se repiten.
// La neurona vive aparte (NeuronCard, fija a la izquierda en todas las pantallas).

struct HomeView: View {
    @ObservedObject var model: AppModel
    @Binding var module: Module
    @Environment(\.uiScale) private var uiScale
    /// La tarea a la que se le dio «Empezar pomodoro» desde la tarjeta grande (abre el diálogo del tiempo).
    @State private var pomodoroFor: TaskItem?

    private static let longDay: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "EEEE d 'de' MMMM"
        return f
    }()
    private static let shortDate: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "d 'de' MMMM"
        return f
    }()
    private static let weekday: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "EEE"
        return f
    }()

    /// Algo que viene: una tarea con fecha o un evento de hoy.
    private struct Coming {
        let title: String
        let when: Date
        let task: TaskItem?
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { _ in
            let now = Clock.now
            let coming = upcoming(now)
            VStack(alignment: .leading, spacing: 20 * uiScale) {
                header(now).staggered(0)
                hero(coming.first, then: coming.dropFirst().first, now: now).staggered(1)
                lists(now).staggered(2)
                flowChart(now).staggered(3)
                moneyLine(now).staggered(4)
            }
            .padding(.top, 6)
        }
        .sheet(item: $pomodoroFor) { t in
            PomodoroTimeSheet(task: t) { minutes in model.pomodoro.start(task: t.title, taskID: t.id, minutes: minutes) }
        }
    }

    // MARK: Datos

    /// Lo que viene, en orden: tareas con fecha (las vencidas primero) y eventos de hoy que no terminaron.
    private func upcoming(_ now: Date) -> [Coming] {
        var out: [Coming] = model.tasks.tasks.filter { !$0.done && $0.due != nil }.map { Coming(title: $0.title, when: $0.due!, task: $0) }
        // Los eventos que se repiten a diario (como «Comienzo») son rutina, no «lo siguiente»: siguen en la lista de Hoy.
        let routine = Set(Dictionary(grouping: model.calendar.week, by: { $0.title.lowercased() })
            .filter { Set($0.value.map { Calendar.current.startOfDay(for: $0.start) }).count >= 3 }.keys)
        out += model.calendar.events.filter { !$0.allDay && $0.end > now && !routine.contains($0.title.lowercased()) }
            .map { Coming(title: $0.title, when: $0.start, task: nil) }
        out.sort { $0.when < $1.when }
        // Sin nada con fecha, la primera tarea sin fecha es lo que sigue.
        if out.isEmpty, let t = model.tasks.tasks.first(where: { !$0.done }) { out = [Coming(title: t.title, when: .distantFuture, task: t)] }
        return out
    }

    private func relative(_ when: Date, now: Date) -> String {
        if when == .distantFuture { return "sin fecha" }
        let mins = Int((when.timeIntervalSince(now) / 60).rounded())
        if mins <= -1 { return abs(mins) < 60 ? "vencida hace \(abs(mins)) min" : (Calendar.current.isDateInToday(when) ? "vencida" : "vencida desde el \(Self.shortDate.string(from: when))") }
        if mins < 1 { return "ahora" }
        if mins < 60 { return "en \(mins) min" }
        let h = mins / 60, m = mins % 60
        if h >= 24 { return "en \(h / 24) \(h / 24 == 1 ? "día" : "días")" }
        return m == 0 ? "en \(h) h" : "en \(h) h \(m) min"
    }

    private func dayWord(_ when: Date, now: Date) -> String {
        if when == .distantFuture { return "Sin fecha" }
        let cal = Calendar.current
        if cal.isDateInToday(when) { return "Hoy a las \(clockText12(when))" }
        if cal.isDateInTomorrow(when) { return "Mañana a las \(clockText12(when))" }
        return "\(Self.shortDate.string(from: when)) a las \(clockText12(when))"
    }

    // MARK: Encabezado

    private func header(_ now: Date) -> some View {
        let hour = Calendar.current.component(.hour, from: now)
        let greeting = hour >= 5 && hour < 12 ? "Buenos días" : (hour >= 12 && hour < 20 ? "Buenas tardes" : "Buenas noches")
        let day = Self.longDay.string(from: now)
        return VStack(alignment: .leading, spacing: 4) {
            Text(day.prefix(1).uppercased() + day.dropFirst()).jfont(14).foregroundStyle(Theme.textDim)
            Text("\(greeting), señor").jfont(34, .semibold).foregroundStyle(Theme.text)
        }
    }

    // MARK: 1) Lo siguiente

    private func hero(_ next: Coming?, then: Coming?, now: Date) -> some View {
        HStack(alignment: .bottom, spacing: 32) {
            VStack(alignment: .leading, spacing: 12) {
                Text("LO SIGUIENTE").jfont(12, .semibold).tracking(2.4).foregroundStyle(Theme.textDim)
                if let next {
                    Text(next.title)
                        .jfont(50, .semibold)
                        .foregroundStyle(Theme.text)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                    let soon = next.when != .distantFuture && next.when.timeIntervalSince(now) < 7200
                    HStack(spacing: 6) {
                        Text(dayWord(next.when, now: now)).foregroundStyle(Theme.text2)
                        if next.when != .distantFuture {
                            Text("·").foregroundStyle(Theme.textDim)
                            Text(relative(next.when, now: now)).foregroundStyle(soon ? Theme.red : Theme.text2)
                        }
                    }
                    .jfont(19)
                } else {
                    Text("Nada pendiente por ahora, señor.").jfont(34, .semibold).foregroundStyle(Theme.text)
                    Text("Su día está despejado.").jfont(19).foregroundStyle(Theme.text2)
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 14) {
                if let then {
                    Text("Después: \(then.title)\(then.when == .distantFuture ? "" : ", \(clockText12(then.when))")")
                        .jfont(15)
                        .foregroundStyle(Theme.text2)
                        .multilineTextAlignment(.trailing)
                        .lineLimit(2)
                }
                if let task = next?.task {
                    Button { pomodoroFor = task } label: {
                        Text("Empezar pomodoro")
                            .jfont(16, .semibold)
                            .padding(.horizontal, 26).padding(.vertical, 13)
                            .background(Capsule().fill(Theme.ink))
                            .foregroundStyle(Theme.onInk)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Empezar pomodoro con \(task.title)")
                }
            }
            .frame(maxWidth: 320 * uiScale, alignment: .trailing)
        }
        .padding(.horizontal, 36).padding(.vertical, 26)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass(radius: 26)
    }

    // MARK: 2) Tu día

    private func lists(_ now: Date) -> some View {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        let allEvents = model.calendar.events.filter { !$0.allDay && $0.end > now }.sorted { $0.start < $1.start }
        let allTasks = model.tasks.tasks.filter { !$0.done }
            .sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }
        let events = allEvents.prefix(4), tasks = allTasks.prefix(4)
        return HStack(alignment: .top, spacing: 56) {
            column("HOY", to: .agenda, more: allEvents.count - events.count) {
                if events.isEmpty { quiet(model.calendar.access == .granted ? "Nada más hoy." : "Sin acceso al calendario.") }
                ForEach(Array(events), id: \.id) { e in
                    line(e.title, trailing: clockText12(e.start), trailingColor: Theme.text2)
                }

            }
            column("TAREAS", to: .tasks, more: allTasks.count - tasks.count) {
                if tasks.isEmpty { quiet("Todo al día, señor.") }
                ForEach(Array(tasks), id: \.id) { t in
                    let d = t.due.map { cal.startOfDay(for: $0) }
                    let attention = d.map { $0 <= today } ?? false
                    line(t.title, trailing: dueText(t.due, today: today), trailingColor: attention ? Theme.red : Theme.textDim)
                }

            }
        }
        .padding(.horizontal, 6)
    }

    private func column<Content: View>(_ title: String, to m: Module, more: Int = 0, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(.smooth(duration: 0.4)) { module = m } } label: {
                HStack {
                    Text(title).jfont(12, .semibold).tracking(2.4).foregroundStyle(Theme.textDim)
                    Image(systemName: "chevron.right").jfont(10, .semibold).foregroundStyle(Theme.textDim)
                    Spacer()
                    if more > 0 { Text("+\(more) más").jfont(12).foregroundStyle(Theme.textDim) }
                }
                .padding(.bottom, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(title), abrir")
            content()
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func line(_ text: String, trailing: String, trailingColor: Color) -> some View {
        HStack {
            Text(text).jfont(17).foregroundStyle(Theme.text).lineLimit(1)
            Spacer(minLength: 12)
            Text(trailing).jfont(15).foregroundStyle(trailingColor)
        }
        .padding(.vertical, 10)
        .overlay(alignment: .top) { Rectangle().fill(Theme.stroke).frame(height: 1) }
        .accessibilityElement(children: .combine)
    }

    private func quiet(_ text: String) -> some View {
        Text(text).jfont(15).foregroundStyle(Theme.textDim)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .top) { Rectangle().fill(Theme.stroke).frame(height: 1) }
    }

    private func dueText(_ due: Date?, today: Date) -> String {
        guard let due else { return "sin fecha" }
        let d = Calendar.current.startOfDay(for: due)
        if d < today { return "vencida" }
        if d == today { return "hoy" }
        return Self.weekday.string(from: due)
    }

    // MARK: Cómo va el mes: lo que entró contra lo que salió (acumulado día a día)

    @ViewBuilder
    private func flowChart(_ now: Date) -> some View {
        let flow = FlujoMes.build(gastos: model.gastos.book.gastos, ingresos: model.gastos.book.ingresos, now: now)
        let pesos: (Int) -> String = { Pesos.format($0) }
        let negative = flow.queda < 0
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 36) {
                Text("ESTE MES").jfont(12, .semibold).tracking(2.4).foregroundStyle(Theme.textDim)
                figure("Entró", pesos(flow.entro), dot: Theme.cyan)
                figure("Salió", pesos(flow.salio), dot: Theme.text2)
                figure(negative ? "Se pasó este mes" : "Le sobró este mes", pesos(abs(flow.queda)), dot: nil, color: negative ? Theme.red : Theme.text)
                Spacer()
            }
            if flow.entro > 0 || flow.salio > 0 {
                let outColor = negative ? Theme.red : Theme.text2
                Chart {
                    ForEach(flow.dias) { d in
                        // Lo que entró: escalones con relleno de Luz que se desvanece hacia abajo.
                        AreaMark(x: .value("Día", d.day), y: .value("Pesos", d.entro), series: .value("Serie", "EntróÁrea"), stacking: .unstacked)
                            .interpolationMethod(.stepEnd)
                            .foregroundStyle(LinearGradient(colors: [Theme.cyan.opacity(0.30), Theme.cyan.opacity(0.0)], startPoint: .top, endPoint: .bottom))
                        LineMark(x: .value("Día", d.day), y: .value("Pesos", d.entro), series: .value("Serie", "Entró"))
                            .interpolationMethod(.stepEnd)
                            .foregroundStyle(Theme.cyan)
                            .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                        // Lo que salió: curva suave, con un relleno apenas visible.
                        AreaMark(x: .value("Día", d.day), y: .value("Pesos", d.salio), series: .value("Serie", "SalióÁrea"), stacking: .unstacked)
                            .interpolationMethod(.monotone)
                            .foregroundStyle(LinearGradient(colors: [outColor.opacity(0.16), outColor.opacity(0.0)], startPoint: .top, endPoint: .bottom))
                        LineMark(x: .value("Día", d.day), y: .value("Pesos", d.salio), series: .value("Serie", "Salió"))
                            .interpolationMethod(.monotone)
                            .foregroundStyle(outColor)
                            .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    }
                    // «Hoy»: una línea fina vertical y un punto al final de cada serie.
                    if let last = flow.dias.last {
                        RuleMark(x: .value("Día", last.day)).foregroundStyle(Color.white.opacity(0.14)).lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
                        PointMark(x: .value("Día", last.day), y: .value("Pesos", last.entro)).foregroundStyle(Theme.cyan).symbolSize(90)
                        PointMark(x: .value("Día", last.day), y: .value("Pesos", last.salio)).foregroundStyle(outColor).symbolSize(90)
                    }
                }
                .chartXScale(domain: 1...flow.daysInMonth)
                .chartYScale(domain: 0...(Double(max(flow.entro, flow.salio, 1)) * 1.08))
                .chartXAxis {
                    AxisMarks(values: [1, 8, 15, 22, flow.daysInMonth]) { v in
                        AxisValueLabel { if let d = v.as(Int.self) { Text("\(d)").jfont(11).foregroundStyle(Theme.textDim) } }
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { v in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 1, dash: [2, 5])).foregroundStyle(Color.white.opacity(0.08))
                        AxisValueLabel { if let n = v.as(Double.self) { Text(compactPesos(n)).jfont(11).foregroundStyle(Theme.textDim) } }
                    }
                }
                .frame(minHeight: 90, maxHeight: .infinity)
                .accessibilityLabel("Gráfica del mes: entró \(pesos(flow.entro)), salió \(pesos(flow.salio))")
            } else {
                Text("Sin movimientos este mes todavía.").jfont(15).foregroundStyle(Theme.textDim)
            }
        }
        .padding(.horizontal, 24).padding(.vertical, 16)
        .frame(maxWidth: .infinity, minHeight: 150, maxHeight: .infinity, alignment: .topLeading)
        .glass(radius: 22)
    }

    private func figure(_ label: String, _ value: String, dot: Color?, color: Color = Theme.text) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if let dot { Circle().fill(dot).frame(width: 8, height: 8) }
            Text(label).jfont(14).foregroundStyle(Theme.text2)
            Text(value).jfont(20, .semibold).foregroundStyle(color)
        }
        .accessibilityElement(children: .combine)
    }

    /// 1.500.000 → «1,5 M»; 500.000 → «500 k».
    private func compactPesos(_ n: Double) -> String {
        if n >= 1_000_000 { return String(format: "%.1f M", n / 1_000_000).replacingOccurrences(of: ".", with: ",") }
        if n >= 1_000 { return "\(Int(n / 1_000)) k" }
        return "\(Int(n))"
    }

    // MARK: 3) La plata, en una línea

    private func moneyLine(_ now: Date) -> some View {
        let pesos: (Double) -> String = { Pesos.format(Int($0.rounded())) }
        return HStack(alignment: .firstTextBaseline) {
            if let libre = model.disponible {
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    Text("Plata disponible hoy").jfont(15).foregroundStyle(Theme.text2)
                    Text(pesos(libre.disponible)).jfont(24, .semibold).foregroundStyle(libre.disponible < 0 ? Theme.red : Theme.text)
                    if let cobro = libre.cobro {
                        Text("hasta el \(Self.shortDate.string(from: cobro))").jfont(14).foregroundStyle(Theme.textDim)
                    }
                }
            } else {
                let s = ExpenseStats.month(model.gastos.book.gastos, now: now)
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    Text("Gastado este mes").jfont(15).foregroundStyle(Theme.text2)
                    Text(Pesos.format(s.total)).jfont(24, .semibold).foregroundStyle(Theme.text)
                }
            }
            Spacer()
            Button { withAnimation(.smooth(duration: 0.4)) { module = .gastos } } label: {
                Text("Ver gastos →").jfont(15).foregroundStyle(Theme.text2)
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 20).padding(.horizontal, 6)
        .overlay(alignment: .top) { Rectangle().fill(Theme.stroke).frame(height: 1) }
    }
}
