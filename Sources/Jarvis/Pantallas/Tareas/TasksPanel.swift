import SwiftUI
import JarvisCore

// MARK: - Tareas

struct TasksPanel: View {
    @ObservedObject var store: TaskStore
    @ObservedObject var pomodoro: PomodoroStore
    @State private var editing: TaskItem?
    /// La tarea a la que se le dio ▶︎ y se le está preguntando cuánto tiempo hay.
    @State private var pomodoroFor: TaskItem?
    @State private var creating = false

    private var cal: Calendar { Calendar.current }
    private var today: Date { cal.startOfDay(for: Date()) }
    private var pending: [TaskItem] { store.tasks.filter { !$0.done } }

    private var overdue: [TaskItem] {
        pending.filter { t in t.due.map { cal.startOfDay(for: $0) < today } ?? false }
            .sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }
    }
    private var dueToday: [TaskItem] {
        pending.filter { t in t.due.map { cal.startOfDay(for: $0) == today } ?? false }
            .sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }
    }
    private var upcoming: [TaskItem] {
        pending.filter { t in t.due.map { cal.startOfDay(for: $0) > today } ?? false }
            .sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }
    }
    private var undated: [TaskItem] { pending.filter { $0.due == nil } }
    private var showLists: Bool { Set(pending.map { $0.list }).count > 1 }

    private var updatedText: String {
        if store.writing { return "Guardando…" }
        if store.loading { return "Actualizando…" }
        guard let d = store.lastUpdated else { return "Sin datos todavía" }
        return "Actualizado \(clockText(d))"
    }

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 0) {
                PanelHeader(icon: "checklist", tint: Theme.cyan, title: "Tareas", subtitle: updatedText) {
                    HStack(spacing: 8) {
                        if !store.writable.isEmpty {
                            Button {
                                creating = true
                            } label: {
                                Image(systemName: "plus")
                                    .jfont(14, .bold)
                                    .frame(width: 32, height: 32)
                                    .background(Circle().fill(Theme.cyan.opacity(0.2)))
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(Theme.cyan)
                            .help("Nueva tarea")
                        }
                        if store.undoCount > 0 {
                            Button {
                                store.undo()
                            } label: {
                                Image(systemName: "arrow.uturn.backward")
                                    .jfont(13, .semibold)
                                    .frame(width: 32, height: 32)
                                    .background(Circle().fill(Color.white.opacity(0.07)))
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(Theme.text)
                            .disabled(store.writing)
                            .help("Deshacer el último cambio")
                        }
                        Button {
                            store.refresh()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .jfont(13, .semibold)
                                .rotationEffect(.degrees(store.loading ? 180 : 0))
                                .animation(.easeInOut(duration: 0.4), value: store.loading)
                                .frame(width: 32, height: 32)
                                .background(Circle().fill(Color.white.opacity(0.07)))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Theme.text)
                        .disabled(store.loading)
                        .help("Releer tus Recordatorios")
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 12)

                if let err = store.error {
                    Label(err, systemImage: "exclamationmark.triangle.fill")
                        .jfont(12)
                        .foregroundStyle(Theme.amber)
                        .padding(.horizontal, 26)
                        .padding(.bottom, 8)
                }

                if pending.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "checkmark.seal.fill")
                            .jfont(44, .light)
                            .foregroundStyle(Theme.green)
                        Text("Todo al día")
                            .jfont(20, .semibold)
                            .foregroundStyle(Theme.text)
                        Text("No tiene tareas pendientes.")
                            .jfont(14)
                            .foregroundStyle(Theme.textDim)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            section("Vencidas", Theme.red, overdue) { t in t.due.map { "venció el " + shortDay($0) } }
                            section("Para hoy", Theme.cyan, dueToday) { t in t.due.map { "a las " + clockText12($0) } }
                            section("Próximas", Theme.neutral, upcoming) { t in t.due.map { shortDay($0) } }
                            section("Sin fecha", Theme.neutral, undated) { _ in nil }
                        }
                        .padding(.horizontal, 18)
                        .padding(.bottom, 18)
                        .padding(.top, 2)
                    }
                }
            }
        }
        .overlay(alignment: .bottom) { toast }
        .sheet(item: $editing) { t in EditTaskSheet(task: t, store: store) }
        .sheet(item: $pomodoroFor) { t in PomodoroTimeSheet(task: t) { minutes in pomodoro.start(task: t.title, taskID: t.id, minutes: minutes) } }
        .sheet(isPresented: $creating) { NewTaskSheet(store: store) }
        .frame(maxHeight: .infinity)
    }

    @ViewBuilder
    private func section(_ title: String, _ color: Color, _ items: [TaskItem],
                         _ meta: @escaping (TaskItem) -> String?) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Circle().fill(color).frame(width: 7, height: 7)
                    Text(title.uppercased())
                        .jfont(12, .semibold)
                        .tracking(1.6)
                        .foregroundStyle(color)
                    Text("\(items.count)")
                        .jfont(12, .medium)
                        .foregroundStyle(Theme.textDim)
                }
                .padding(.leading, 4)
                ForEach(items) { item in
                    TaskRow(
                        item: item, color: color, meta: meta(item),
                        listName: showLists ? item.list : nil,
                        writable: store.isWritable(item),
                        onComplete: { store.complete(item) },
                        onEdit: { editing = item },
                        pomodoroMarked: pomodoro.isMarked(item),
                        pomodoroRunning: pomodoro.isRunning(for: item),
                        onToggleMark: { pomodoro.toggleMark(item) },
                        onStartPomodoro: { pomodoroFor = item }
                    )
                }
            }
        }
    }
}
