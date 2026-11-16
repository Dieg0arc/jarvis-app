import SwiftUI
import JarvisCore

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
            let newDue = DueFormat.string(due)
            let oldDue = task.due.map { DueFormat.string($0) }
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
