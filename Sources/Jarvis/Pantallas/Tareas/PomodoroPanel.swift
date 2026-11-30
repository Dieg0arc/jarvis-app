import SwiftUI
import JarvisCore

/// El apartado «Pomodoro» de la app: con un pomodoro en marcha, una vista grande de cristal (anillo con el tiempo, la tarea,
/// todo el plan de bloques, qué sigue y los controles); sin pomodoro, tus tareas marcadas con ⏱ para empezar desde aquí.
/// Al empezar un pomodoro, la app te trae a esta pestaña sola.
struct PomodoroPanel: View {
    @ObservedObject var pomodoro: PomodoroStore
    @ObservedObject var store: TaskStore
    let onGoTasks: () -> Void
    @State private var starting: TaskItem?

    private var marked: [TaskItem] { store.tasks.filter { !$0.done && pomodoro.isMarked($0) } }

    private var subtitle: String {
        guard let s = pomodoro.session else { return "Elige una tarea para empezar" }
        return pomodoro.isPaused ? "En pausa" : s.phase.name
    }

    var body: some View {
        GlassCard {
            ZStack {
                glow
                VStack(spacing: 0) {
                    PanelHeader(icon: "timer", tint: Theme.cyan, title: "Pomodoro", subtitle: subtitle) { EmptyView() }
                        .padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 12)
                    if let s = pomodoro.session { running(s) } else { idle }
                }
            }
        }
        .sheet(item: $starting) { t in
            PomodoroTimeSheet(task: t) { minutes in pomodoro.start(task: t.title, taskID: t.id, minutes: minutes) }
        }
        .frame(maxHeight: .infinity)
    }

    /// Un resplandor del color de la fase detrás del anillo (coral en enfoque, verde en descanso).
    private var glow: some View {
        let tint = pomodoro.session.map { $0.phase == .focus ? Theme.focus : Theme.rest } ?? Theme.cyan
        return RadialGradient(colors: [tint.opacity(pomodoro.session == nil ? 0.05 : 0.17), .clear], center: .center, startRadius: 0, endRadius: 520)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .allowsHitTesting(false)
            .animation(.easeInOut(duration: 0.6), value: pomodoro.session?.phase)
    }

    // MARK: En marcha

    private func running(_ s: PomodoroSession) -> some View {
        let focus = s.phase == .focus
        let tint = focus ? Theme.focus : Theme.rest
        let at = pomodoro.clockNow
        let left = s.remaining(now: at)
        let paused = pomodoro.isPaused
        return VStack(spacing: 26) {
            Spacer(minLength: 0)
            VStack(spacing: 6) {
                Text(s.task.isEmpty ? "Sin tarea" : s.task)
                    .jfont(24, .semibold)
                    .foregroundStyle(Theme.text)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                Text("Pomodoro \(s.focusNumber) de \(s.focusTotal)")
                    .jfont(14)
                    .foregroundStyle(Theme.textDim)
            }

            ZStack {
                Circle().stroke(Color.white.opacity(0.07), lineWidth: 14)
                Circle()
                    .trim(from: 0, to: max(0.004, s.progress(now: at)))
                    .stroke(tint, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .opacity(paused ? 0.45 : 1)
                    .shadow(color: tint.opacity(paused ? 0 : 0.45), radius: 14)
                VStack(spacing: 6) {
                    Text(PomodoroSession.clock(left))
                        .font(.system(size: 76, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Theme.text)
                        .contentTransition(.numericText())
                        .opacity(!paused && left <= 10 && Int(left) % 2 == 0 ? 0.55 : 1)
                    Text(paused ? "En pausa" : s.phase.name)
                        .jfont(15, .medium)
                        .foregroundStyle(paused ? Theme.textDim : tint)
                }
            }
            .frame(width: 300, height: 300)

            HStack(spacing: 24) {
                RoundButton(icon: "stop.fill", size: 52, filled: false, help: "Detener el pomodoro") { pomodoro.stop() }
                RoundButton(icon: paused ? "play.fill" : "pause.fill", size: 76, filled: true, help: paused ? "Reanudar" : "Pausar") { pomodoro.togglePause() }
                RoundButton(icon: "forward.end.fill", size: 52, filled: false,
                            help: focus ? "Saltar al descanso" : "Saltar al siguiente pomodoro") { pomodoro.skip() }
            }

            VStack(spacing: 10) {
                planBar(s, at: at)
                HStack(spacing: 8) {
                    if let n = s.next() {
                        Text("Después: \(n.phase.name.lowercased()) de \(n.current.minutes) min")
                    } else {
                        Text("Es el último bloque")
                    }
                    Text("·")
                    Text("Todo termina a las \(endText(s.planEnd))")
                }
                .jfont(13)
                .foregroundStyle(Theme.textDim)
            }
            .frame(maxWidth: 520)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 40)
        .padding(.bottom, 28)
        .frame(maxWidth: .infinity)
    }

    /// Todo el plan en una línea: cada bloque es un tramo (coral = enfoque, verde = descanso), lleno si ya pasó y a medias el de ahora.
    private func planBar(_ s: PomodoroSession, at: Date) -> some View {
        GeometryReader { g in
            let total = Double(s.blocks.reduce(0) { $0 + $1.minutes })
            let gap: CGFloat = 4
            let usable = g.size.width - gap * CGFloat(max(0, s.blocks.count - 1))
            HStack(spacing: gap) {
                ForEach(Array(s.blocks.enumerated()), id: \.offset) { i, b in
                    let w = max(6, usable * CGFloat(Double(b.minutes) / total))
                    let color = b.phase == .focus ? Theme.focus : Theme.rest
                    ZStack(alignment: .leading) {
                        Capsule().fill(color.opacity(0.18))
                        if i < s.index { Capsule().fill(color) }
                        else if i == s.index { Capsule().fill(color).frame(width: max(6, w * CGFloat(s.progress(now: at)))) }
                    }
                    .frame(width: w)
                }
            }
        }
        .frame(height: 8)
    }

    // MARK: Sin pomodoro

    @ViewBuilder
    private var idle: some View {
        if marked.isEmpty {
            VStack(spacing: 12) {
                Spacer(minLength: 0)
                Image(systemName: "timer").jfont(46, .light).foregroundStyle(Theme.textDim)
                Text("Sin tareas de pomodoro").jfont(20, .semibold).foregroundStyle(Theme.text)
                Text("Marca una tarea con ⏱ en Tareas y aparece aquí para empezarla.")
                    .jfont(14)
                    .foregroundStyle(Theme.textDim)
                    .multilineTextAlignment(.center)
                Button(action: onGoTasks) {
                    Text("Ir a Tareas")
                        .jfont(14, .semibold)
                        .padding(.horizontal, 18).padding(.vertical, 9)
                        .background(Capsule().fill(Theme.ink))
                        .foregroundStyle(Theme.onInk)
                }
                .buttonStyle(.plain)
                .padding(.top, 6)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
            .padding(24)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text("TAREAS DE POMODORO")
                        .jfont(12, .semibold).tracking(1.6)
                        .foregroundStyle(Theme.textDim)
                        .padding(.leading, 4)
                    ForEach(marked) { t in
                        Button { starting = t } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "play.circle.fill").jfont(24, .light).foregroundStyle(Theme.cyan)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(t.title).jfont(16, .medium).foregroundStyle(Theme.text).lineLimit(2)
                                    if let d = t.due {
                                        Text(dueText(d)).jfont(12).foregroundStyle(Theme.textDim)
                                    }
                                }
                                Spacer(minLength: 8)
                                Text("Empezar")
                                    .jfont(13, .semibold)
                                    .padding(.horizontal, 14).padding(.vertical, 7)
                                    .background(Capsule().fill(Theme.ink))
                                    .foregroundStyle(Theme.onInk)
                            }
                            .padding(.horizontal, 14).padding(.vertical, 12)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.05)))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
        }
    }

    // MARK: Textos

    private func endText(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_CO")
        f.dateFormat = "h:mm a"
        return f.string(from: d).lowercased()
    }

    private func dueText(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_CO")
        f.dateFormat = Calendar.current.isDateInToday(d) ? "'Hoy' h:mm a" : "d MMM"
        return f.string(from: d)
    }
}
