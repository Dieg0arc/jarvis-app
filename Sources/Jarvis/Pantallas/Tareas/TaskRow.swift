import SwiftUI
import JarvisCore

struct TaskRow: View {
    let item: TaskItem
    let color: Color
    let meta: String?
    let listName: String?
    let writable: Bool
    let onComplete: () -> Void
    let onEdit: () -> Void
    @State private var hover = false

    /// Una sola línea con prioridad, fecha y (si cabe) lista, para que no se parta ni se corte.
    private func metaLine(_ includeList: Bool) -> Text {
        var parts: [Text] = []
        if item.high {
            parts.append((Text(Image(systemName: "flag.fill")) + Text(" Alta")).foregroundColor(Theme.red))
        }
        if let meta { parts.append(Text(meta).foregroundColor(color)) }
        if includeList, let listName, !listName.isEmpty { parts.append(Text(listName).foregroundColor(Theme.textDim)) }
        guard var line = parts.first else { return Text("") }
        for p in parts.dropFirst() { line = line + Text("  ·  ").foregroundColor(Theme.textDim) + p }
        return line
    }

    private var hasMeta: Bool { item.high || meta != nil || !(listName ?? "").isEmpty }

    var body: some View {
        HStack(spacing: 12) {
            if writable {
                Button(action: onComplete) {
                    Image(systemName: hover ? "checkmark.circle" : "circle")
                        .jfont(22, .light)
                        .foregroundStyle(color)
                }
                .buttonStyle(.plain)
                .help("Marcar como completada")
            } else {
                Image(systemName: "lock.fill")
                    .jfont(15)
                    .foregroundStyle(Theme.textDim.opacity(0.7))
                    .frame(width: 22)
                    .help("Lista protegida: solo lectura")
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .jfont(15, .medium)
                    .foregroundStyle(Theme.text)
                    .lineLimit(2)
                if hasMeta {
                    ViewThatFits(in: .horizontal) {
                        metaLine(true).fixedSize()
                        metaLine(false).fixedSize()
                    }
                    .jfont(12, .medium)
                }
                if let notes = item.notes, !notes.isEmpty {
                    Text(notes)
                        .jfont(12)
                        .foregroundStyle(Theme.textDim)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 6)
            if writable {
                Button(action: onEdit) {
                    Image(systemName: "pencil")
                        .jfont(13, .semibold)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.text)
                .opacity(hover ? 1 : 0.35)
                .help("Editar tarea")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .onHover { hover = $0 }
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(hover ? 0.07 : 0.03)))
    }
}
