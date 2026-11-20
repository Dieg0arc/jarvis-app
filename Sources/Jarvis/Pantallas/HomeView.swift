import SwiftUI
import JarvisCore

// MARK: - Inicio (variante «Oscuro · neurona híbrida»)
//
// A la izquierda, la neurona (tocarla enciende o apaga el micrófono), lo que Jarvis dice o propone y donde le escribes.
// A la derecha, tu día en números: gasto del mes, de hoy, tareas y agenda; la gráfica del mes, las categorías y lo que Jarvis nota.
// Todo sale de datos reales (tareas, agenda, gastos.json); sin datos, cada tarjeta explica cómo empezar.

struct HomeView: View {
    @ObservedObject var model: AppModel
    @Binding var module: Module
    @Environment(\.uiScale) private var uiScale

    private var jarvis: JarvisClient { model.jarvis }
    private var voice: VoiceService { model.voice }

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
                HStack(alignment: .top, spacing: 16) {
                    neuronCard
                        .frame(width: 300 * uiScale)
                    VStack(spacing: 16) {
                        kpiRow(stats, now: now)
                            .frame(height: 104 * uiScale)
                        HStack(spacing: 16) {
                            SpendChartCard(stats: stats, budget: book.presupuesto)
                            CategoryCard(stats: stats)
                                .frame(width: 300 * uiScale)
                        }
                        .frame(maxHeight: .infinity)
                        bottomRow(book: book, now: now)
                            .frame(height: 176 * uiScale)
                    }
                }
                .frame(maxHeight: .infinity)
            }
        }
    }

    // MARK: Encabezado

    private func header(_ now: Date) -> some View {
        let hour = Calendar.current.component(.hour, from: now)
        let greeting = hour >= 5 && hour < 12 ? "Buenos días" : (hour >= 12 && hour < 20 ? "Buenas tardes" : "Buenas noches")
        let day = Self.longDay.string(from: now)
        return VStack(alignment: .leading, spacing: 4) {
            Text("\(greeting), señor").jfont(34, .medium).foregroundStyle(Theme.text)
            Text("\(day.prefix(1).uppercased() + day.dropFirst()) · así va su mes").jfont(14).foregroundStyle(Theme.textDim)
        }
    }

    // MARK: La neurona

    private var neuronCard: some View {
        VStack(spacing: 0) {
            HStack {
                Text("JARVIS").jfont(11, .semibold).tracking(3).foregroundStyle(Color.white.opacity(0.7))
                Spacer()
                HStack(spacing: 6) {
                    Circle().fill(jarvis.online ? Color.white : Theme.red).frame(width: 6, height: 6)
                    Text(jarvis.online ? "En línea" : "Apagado").jfont(12).foregroundStyle(Color.white.opacity(0.7))
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)

            NeuronView(state: model.orbState, meter: voice.meter)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .frame(minHeight: 190)
                .contentShape(Rectangle())
                .onTapGesture { model.toggleVoice() }
                .onHover { inside in
                    if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() }
                }
                .help(voice.active ? "Apagar el micrófono" : "Tocar para hablarle a Jarvis")
                .accessibilityElement()
                .accessibilityLabel("Neurona de Jarvis, \(model.orbCaption.lowercased())")
                .accessibilityHint(voice.active ? "Apaga el micrófono" : "Enciende el micrófono para hablarle")
                .accessibilityAddTraits(.isButton)

            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    if voice.active {
                        Image(systemName: "mic.fill").jfont(11).symbolEffect(.pulse, isActive: voice.hearing)
                    }
                    Text(model.orbCaption).jfont(12, .medium).tracking(3)
                }
                .foregroundStyle(jarvis.online ? Color.white : Theme.red.opacity(0.9))
                reply
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 112, alignment: .top)

            input
                .padding(16)
        }
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color(hex: 0x0B0E13)))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(Color.white.opacity(0.07), lineWidth: 1))
    }

    /// Lo último que dijo Jarvis, una propuesta para confirmar, o cómo empezar. La conversación completa está en «Charla».
    @ViewBuilder
    private var reply: some View {
        if let last = model.chat.last, last.role == .assistant {
            if last.proposal != nil {
                ProposalCard(message: last, onConfirm: model.confirm, onCancel: model.cancel, compact: true)
            } else {
                VStack(spacing: 6) {
                    Text(markdown(last.text.components(separatedBy: "\n\n").first ?? last.text))
                        .jfont(13)
                        .foregroundStyle(Color.white.opacity(0.88))
                        .lineLimit(4)
                        .multilineTextAlignment(.center)
                    if last.text.count > 170 || last.text.contains("\n\n") {
                        Button("Ver todo") { withAnimation { module = .chat } }
                            .buttonStyle(.plain)
                            .jfont(12, .medium)
                            .foregroundStyle(Color.white.opacity(0.7))
                    }
                }
            }
        } else if jarvis.thinking {
            Text("Pensando…").jfont(13).foregroundStyle(Color.white.opacity(0.7))
        } else {
            Text(model.orbHint.isEmpty ? "Dime «gasté 38 mil en almuerzo» y lo anoto." : model.orbHint)
                .jfont(13)
                .foregroundStyle(voice.ignoredLine != nil && !voice.hearing ? Theme.amber : Color.white.opacity(0.6))
                .multilineTextAlignment(.center)
                .lineLimit(3)
        }
    }

    private var input: some View {
        HStack(spacing: 8) {
            TextField(jarvis.online ? "Pregunta o pide algo…" : "Jarvis está apagado", text: $model.input)
                .textFieldStyle(.plain)
                .jfont(14)
                .foregroundStyle(Color.white)
                .disabled(!jarvis.online)
                .onSubmit(model.send)
            Button(action: model.send) {
                Image(systemName: "arrow.up")
                    .jfont(13, .bold)
                    .foregroundStyle(Theme.onInk)
                    .frame(width: 32 * uiScale, height: 32 * uiScale)
                    .background(Circle().fill(Color.white))
            }
            .buttonStyle(.plain)
            .disabled(!jarvis.online || jarvis.thinking || model.input.trimmingCharacters(in: .whitespaces).isEmpty)
            .opacity(model.input.trimmingCharacters(in: .whitespaces).isEmpty ? 0.35 : 1)
            .accessibilityLabel("Enviar")
        }
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .frame(height: 46 * uiScale)
        .background(Capsule().fill(Color.white.opacity(0.08)))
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

        return HStack(spacing: 16) {
            Button { withAnimation { module = .gastos } } label: {
                KPICard(title: "Gastado en \(month)", value: Pesos.format(stats.total), note: change, noteColor: changeColor)
            }
            .buttonStyle(.plain)
            .help("Ver Gastos")
            KPICard(title: "Gasto de hoy", value: Pesos.format(stats.today),
                    note: stats.count > 0 ? "promedio diario \(Pesos.format(stats.average))" : "nada anotado hoy")
            Button { withAnimation { module = .tasks } } label: {
                KPICard(title: "Tareas pendientes", value: "\(pending)", note: t.detail, noteColor: overdue > 0 ? Theme.red : Theme.textDim)
            }
            .buttonStyle(.plain)
            Button { withAnimation { module = .agenda } } label: {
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
        Button { withAnimation { module = m } } label: {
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
