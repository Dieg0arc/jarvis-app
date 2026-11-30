import SwiftUI
import JarvisCore

/// «¿Cuánto tiempo tienes?»: se abre al dar ▶︎ a una tarea marcada como pomodoro. Al confirmar empieza el reloj.
struct PomodoroTimeSheet: View {
    let task: TaskItem
    let onStart: (Int) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var minutes = 60
    private let quick = [30, 60, 90, 120, 180]

    private var plan: [PomodoroBlock] { PomodoroPlan.blocks(totalMinutes: minutes) }
    private var focusCount: Int { plan.filter { $0.phase == .focus }.count }
    private var endsAt: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_CO")
        f.dateFormat = "h:mm a"
        return f.string(from: Date().addingTimeInterval(TimeInterval(minutes * 60))).lowercased()
    }

    var body: some View {
        ZStack {
            SheetBackground()
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 10) {
                    Image(systemName: "timer").jfont(22, .semibold).foregroundStyle(Theme.focus)
                    Text("Pomodoro").jfont(22, .semibold).foregroundStyle(Theme.text)
                }
                Text(task.title)
                    .jfont(15, .medium)
                    .foregroundStyle(Theme.textDim)
                    .lineLimit(2)

                VStack(alignment: .leading, spacing: 10) {
                    FieldLabel("¿Cuánto tiempo tienes?")
                    HStack(spacing: 8) {
                        ForEach(quick, id: \.self) { m in
                            Button { minutes = m } label: {
                                Text(m < 60 ? "\(m) min" : m % 60 == 0 ? "\(m / 60) h" : "\(m / 60) h \(m % 60)")
                                    .jfont(13, .semibold)
                                    .padding(.horizontal, 12).padding(.vertical, 8)
                                    .background(Capsule().fill(minutes == m ? Theme.ink : Color.white.opacity(0.07)))
                                    .foregroundStyle(minutes == m ? Theme.onInk : Theme.text)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Stepper(value: $minutes, in: PomodoroPlan.minTotal...PomodoroPlan.maxTotal, step: 5) {
                        Text(PomodoroTalk.durationText(minutes)).jfont(15, .medium).foregroundStyle(Theme.text)
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("\(focusCount) \(focusCount == 1 ? "pomodoro" : "pomodoros") · termina a las \(endsAt)")
                    Text("Al cumplir todo el tiempo, la tarea se marca como hecha.")
                }
                .jfont(13)
                .foregroundStyle(Theme.textDim)

                HStack {
                    Spacer()
                    Button("Cancelar") { dismiss() }
                        .buttonStyle(.plain)
                        .foregroundStyle(Theme.textDim)
                        .padding(.horizontal, 10)
                        .keyboardShortcut(.cancelAction)
                    Button {
                        onStart(minutes)
                        dismiss()
                    } label: {
                        Label("Empezar", systemImage: "play.fill")
                    }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.focus)
                }
            }
            .padding(26)
        }
        .frame(width: 440)
    }
}
