import SwiftUI

private let priorityOptions = ["ninguna", "baja", "media", "alta"]

private func priorityLabel(_ p: String) -> String {
    switch p {
    case "alta": return "Alta"
    case "media": return "Media"
    case "baja": return "Baja"
    default: return "Ninguna"
    }
}

private struct FieldBox: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
    }
}

private extension View {
    func fieldBox() -> some View { modifier(FieldBox()) }
}

private struct FieldLabel: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased())
            .jfont(11, .semibold)
            .tracking(1.4)
            .foregroundStyle(Theme.textDim)
    }
}

private struct SheetBackground: View {
    var body: some View {
        LinearGradient(colors: [Theme.bgTop, Theme.bgBottom], startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
    }
}

// MARK: - Editar una tarea

struct EditTaskSheet: View {
    let task: TaskItem
    @ObservedObject var store: TaskStore
    @Environment(\.dismiss) private var dismiss

    @State private var title: String
    @State private var hasDue: Bool
    @State private var due: Date
    @State private var priority: String
    @State private var notes: String

    init(task: TaskItem, store: TaskStore) {
        self.task = task
        self.store = store
        _title = State(initialValue: task.title)
        _hasDue = State(initialValue: task.due != nil)
        _due = State(initialValue: task.due ?? Date().addingTimeInterval(3600))
        _priority = State(initialValue: task.priority)
        _notes = State(initialValue: task.notes ?? "")
    }

    /// Recordatorios no permite quitar una fecha por script.
    private var dueLocked: Bool { task.due != nil }

    /// Solo incluye los campos que realmente cambiaron. Nil si no hay cambios.
    private var command: [String: Any]? {
        var cmd: [String: Any] = ["action": "update", "id": task.rid]
        var changed = false
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if t != task.title { cmd["title"] = t; changed = true }
        if hasDue {
            let newDue = Writer.dueString(due)
            let oldDue = task.due.map { Writer.dueString($0) }
            if newDue != oldDue { cmd["due"] = newDue; changed = true }
        }
        if priority != task.priority { cmd["priority"] = priority; changed = true }
        let n = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if n != (task.notes ?? "") { cmd["notes"] = n; changed = true }
        return changed ? cmd : nil
    }

    var body: some View {
        ZStack {
            SheetBackground()
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Editar tarea")
                        .jfont(22, .semibold)
                        .foregroundStyle(Theme.text)
                    Text("Lista: \(task.list)")
                        .jfont(12)
                        .foregroundStyle(Theme.textDim)
                }

                VStack(alignment: .leading, spacing: 8) {
                    FieldLabel("Título")
                    TextField("Título", text: $title)
                        .textFieldStyle(.plain)
                        .jfont(16)
                        .foregroundStyle(Theme.text)
                        .fieldBox()
                }

                VStack(alignment: .leading, spacing: 8) {
                    FieldLabel("Fecha y hora")
                    HStack(spacing: 14) {
                        Toggle("Con fecha", isOn: $hasDue)
                            .toggleStyle(.switch)
                            .tint(Theme.cyan)
                            .disabled(dueLocked)
                        if hasDue {
                            DatePicker("", selection: $due, displayedComponents: [.date, .hourAndMinute])
                                .labelsHidden()
                        }
                    }
                    if dueLocked {
                        Text("Recordatorios no permite quitar una fecha; puedes cambiarla por otra.")
                            .jfont(11)
                            .foregroundStyle(Theme.textDim)
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    FieldLabel("Prioridad")
                    Picker("", selection: $priority) {
                        ForEach(priorityOptions, id: \.self) { Text(priorityLabel($0)).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                VStack(alignment: .leading, spacing: 8) {
                    FieldLabel("Notas")
                    TextEditor(text: $notes)
                        .jfont(14)
                        .scrollContentBackground(.hidden)
                        .foregroundStyle(Theme.text)
                        .frame(height: 90)
                        .fieldBox()
                }

                HStack {
                    Spacer()
                    Button("Cancelar") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                    Button("Guardar") { save() }
                        .keyboardShortcut(.defaultAction)
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.cyan.opacity(0.9))
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty || command == nil)
                }
            }
            .padding(26)
        }
        .frame(width: 480)
        .preferredColorScheme(.dark)
    }

    private func save() {
        guard let cmd = command else { dismiss(); return }
        store.edit(task, command: cmd)
        dismiss()
    }
}

// MARK: - Nueva tarea

struct NewTaskSheet: View {
    @ObservedObject var store: TaskStore
    @Environment(\.dismiss) private var dismiss

    @State private var list: String
    @State private var title = ""
    @State private var hasDue = false
    @State private var due = Date().addingTimeInterval(3600)
    @State private var priority = "ninguna"
    @State private var notes = ""

    init(store: TaskStore) {
        self.store = store
        _list = State(initialValue: store.writable.sorted().first ?? "")
    }

    private var lists: [String] { store.writable.sorted() }

    private var canSave: Bool {
        !list.isEmpty && !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        ZStack {
            SheetBackground()
            VStack(alignment: .leading, spacing: 18) {
                Text("Nueva tarea")
                    .jfont(22, .semibold)
                    .foregroundStyle(Theme.text)

                if lists.count > 1 {
                    VStack(alignment: .leading, spacing: 8) {
                        FieldLabel("Lista")
                        Picker("", selection: $list) {
                            ForEach(lists, id: \.self) { Text($0).tag($0) }
                        }
                        .labelsHidden()
                    }
                } else if let only = lists.first {
                    Text("Se creará en la lista: \(only)")
                        .jfont(12)
                        .foregroundStyle(Theme.textDim)
                } else {
                    Text("No hay listas habilitadas para escritura.")
                        .jfont(13)
                        .foregroundStyle(Theme.amber)
                }

                VStack(alignment: .leading, spacing: 8) {
                    FieldLabel("Título")
                    TextField("¿Qué hay que hacer?", text: $title)
                        .textFieldStyle(.plain)
                        .jfont(16)
                        .foregroundStyle(Theme.text)
                        .fieldBox()
                }

                VStack(alignment: .leading, spacing: 8) {
                    FieldLabel("Fecha y hora")
                    HStack(spacing: 14) {
                        Toggle("Con fecha", isOn: $hasDue)
                            .toggleStyle(.switch)
                            .tint(Theme.cyan)
                        if hasDue {
                            DatePicker("", selection: $due, displayedComponents: [.date, .hourAndMinute])
                                .labelsHidden()
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    FieldLabel("Prioridad")
                    Picker("", selection: $priority) {
                        ForEach(priorityOptions, id: \.self) { Text(priorityLabel($0)).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                VStack(alignment: .leading, spacing: 8) {
                    FieldLabel("Notas (opcional)")
                    TextEditor(text: $notes)
                        .jfont(14)
                        .scrollContentBackground(.hidden)
                        .foregroundStyle(Theme.text)
                        .frame(height: 80)
                        .fieldBox()
                }

                HStack {
                    Spacer()
                    Button("Cancelar") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                    Button("Crear") { save() }
                        .keyboardShortcut(.defaultAction)
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.cyan.opacity(0.9))
                        .disabled(!canSave)
                }
            }
            .padding(26)
        }
        .frame(width: 480)
        .preferredColorScheme(.dark)
    }

    private func save() {
        var cmd: [String: Any] = [
            "action": "create",
            "list": list,
            "title": title.trimmingCharacters(in: .whitespacesAndNewlines),
            "priority": priority,
        ]
        if hasDue { cmd["due"] = Writer.dueString(due) }
        let n = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !n.isEmpty { cmd["notes"] = n }
        store.perform(cmd, success: "Tarea creada")
        dismiss()
    }
}

// MARK: - Aviso de resultado (con botón Deshacer)

extension TasksPanel {
    var toast: some View {
        Group {
            if let m = store.message {
                HStack(spacing: 10) {
                    Image(systemName: store.messageIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(store.messageIsError ? Theme.red : Theme.green)
                    Text(m)
                        .jfont(14, .medium)
                        .foregroundStyle(Theme.text)
                        .lineLimit(3)
                    if !store.messageIsError && store.undoCount > 0 {
                        Button("Deshacer") { store.undo() }
                            .buttonStyle(.plain)
                            .jfont(14, .semibold)
                            .foregroundStyle(Theme.cyan)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .background(Capsule().fill(Color(hex: 0x141C30)))
                .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))
                .padding(.bottom, 16)
                .padding(.horizontal, 20)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.25), value: store.message)
    }
}
