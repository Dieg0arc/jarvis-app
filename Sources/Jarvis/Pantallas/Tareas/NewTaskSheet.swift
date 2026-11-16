import SwiftUI
import JarvisCore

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
        if hasDue { cmd["due"] = DueFormat.string(due) }
        let n = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !n.isEmpty { cmd["notes"] = n }
        store.perform(cmd, success: "Tarea creada")
        dismiss()
    }
}
