import SwiftUI
import JarvisCore

/// Columna derecha: tu día en una línea de tiempo, con los eventos de tu calendario y,
/// en los huecos libres, el plan que Jarvis propone (bloques punteados).
struct AgendaPanel: View {
    @ObservedObject var calendar: CalendarStore
    let tasks: [TaskItem]

    @Environment(\.uiScale) private var uiScale
    private var hourHeight: CGFloat { 44 * uiScale }
    private let gutter: CGFloat = 52

    var body: some View {
        GlassCard {
            TimelineView(.periodic(from: .now, by: 60)) { _ in
                content(now: Clock.now)
            }
        }
        .frame(maxHeight: .infinity)
    }

    // MARK: Contenido

    @ViewBuilder
    private func content(now: Date) -> some View {
        let timed = calendar.events.filter { !$0.allDay }
        let allDay = calendar.events.filter { $0.allDay }
        let slots = FreeSlots.compute(events: calendar.events, day: now, now: now)
        let plan = Briefing.schedule(now: now, tasks: tasks.filter { !$0.done }, slots: slots)
        let freeMin = slots.reduce(0) { $0 + $1.minutes }

        VStack(alignment: .leading, spacing: 0) {
            header(now: now, events: timed.count + allDay.count, freeMin: freeMin)

            if calendar.access == .denied {
                deniedView
            } else {
                if !allDay.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(allDay) { e in
                                Text(e.title)
                                    .jfont(12, .medium)
                                    .foregroundStyle(Theme.text)
                                    .padding(.horizontal, 10).padding(.vertical, 5)
                                    .background(Capsule().fill(Theme.violet.opacity(0.2)))
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 10)
                }
                timeline(now: now, events: timed, plan: plan.blocks)
                if calendar.access == .granted && slots.isEmpty {
                    Text("Ya no te quedan huecos libres hoy.")
                        .jfont(12)
                        .foregroundStyle(Theme.textDim)
                        .padding(.horizontal, 22)
                        .padding(.bottom, 16)
                        .padding(.top, 10)
                } else if calendar.access == .granted && !plan.left.isEmpty {
                    Text("No caben hoy: " + plan.left.map { $0.title }.joined(separator: ", "))
                        .jfont(12)
                        .foregroundStyle(Theme.textDim)
                        .lineLimit(2)
                        .padding(.horizontal, 22)
                        .padding(.bottom, 14)
                        .padding(.top, 4)
                }
            }
        }
    }

    private func header(now: Date, events: Int, freeMin: Int) -> some View {
        PanelHeader(icon: "calendar", tint: Theme.cyan, title: "Agenda", subtitle: subtitle(events: events, freeMin: freeMin)) {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .strokeBorder(Theme.cyan.opacity(0.8), style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                    .frame(width: 14, height: 10)
                Text("plan")
                    .jfont(11)
                    .foregroundStyle(Theme.textDim)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 12)
    }

    private func subtitle(events: Int, freeMin: Int) -> String {
        switch calendar.access {
        case .unknown: return "Leyendo tu calendario…"
        case .denied: return "Sin permiso para leer el calendario"
        case .granted:
            let e = events == 0 ? "Sin eventos" : (events == 1 ? "1 evento" : "\(events) eventos")
            let h = freeMin / 60, m = freeMin % 60
            let free = h > 0 ? (m > 0 ? "\(h) h \(m) min" : "\(h) h") : "\(m) min"
            return freeMin > 0 ? "\(e) · \(free) libres" : "\(e) · sin huecos libres"
        }
    }

    private var deniedView: some View {
        VStack(spacing: 12) {
            Image(systemName: "calendar.badge.exclamationmark")
                .jfont(34, .light)
                .foregroundStyle(Theme.amber)
            Text("Jarvis no puede ver tu calendario")
                .jfont(15, .semibold)
                .foregroundStyle(Theme.text)
            Text("Actívalo en Ajustes del Sistema → Privacidad y seguridad → Calendarios.")
                .jfont(12)
                .foregroundStyle(Theme.textDim)
                .multilineTextAlignment(.center)
            Button("Abrir Ajustes") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                    NSWorkspace.shared.open(url)
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.cyan.opacity(0.9))
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Línea de tiempo

    private func hourValue(_ d: Date) -> Double {
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        return Double(c.hour ?? 0) + Double(c.minute ?? 0) / 60
    }

    private func timeline(now: Date, events: [CalEvent], plan: [Briefing.PlanBlock]) -> some View {
        // El rango se ajusta para que quepan los eventos y el plan (por defecto, de 07:00 a 21:00).
        let starts = events.map { hourValue($0.start) } + plan.map { hourValue($0.start) }
        let ends = events.map { hourValue($0.end) } + plan.map { hourValue($0.end) }
        let lo = max(0, floor(min(7.0, starts.min() ?? 7.0)))
        let hi = min(24, ceil(max(21.0, ends.max() ?? 21.0)))
        let total = CGFloat(hi - lo) * hourHeight + 20
        let nowY = CGFloat(hourValue(now) - lo) * hourHeight
        let showNow = hourValue(now) >= lo && hourValue(now) <= hi

        func y(_ d: Date) -> CGFloat { CGFloat(hourValue(d) - lo) * hourHeight }

        return ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                ZStack(alignment: .topLeading) {
                    // Líneas de hora
                    ForEach(Array(Int(lo)...Int(hi)), id: \.self) { h in
                        HStack(spacing: 8) {
                            Text(String(format: "%02d:00", h))
                                .jfont(11).monospacedDigit()
                                .foregroundStyle(Theme.textDim.opacity(0.9))
                                .frame(width: 44, alignment: .leading)
                            Rectangle().fill(Color.white.opacity(0.07)).frame(height: 1)
                        }
                        .offset(y: CGFloat(Double(h) - lo) * hourHeight - 7)
                    }

                    // Eventos reales
                    ForEach(events) { e in
                        let h = max(22, y(e.end) - y(e.start))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(e.title)
                                .jfont(13, .semibold)
                                .foregroundStyle(Theme.text)
                                .lineLimit(1)
                            if h >= 40 {
                                Text("\(clockText12(e.start))–\(clockText12(e.end))")
                                    .jfont(11)
                                    .foregroundStyle(Theme.textDim)
                            }
                        }
                        .padding(.horizontal, 10)
                        .frame(maxWidth: .infinity, minHeight: h, maxHeight: h, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.violet.opacity(0.22)))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.violet.opacity(0.5), lineWidth: 1))
                        .padding(.leading, gutter)
                        .offset(y: y(e.start))
                    }

                    // Plan de Jarvis en los huecos libres
                    ForEach(plan) { b in
                        let h = max(22, y(b.end) - y(b.start))
                        HStack(spacing: 6) {
                            Text(b.task.title)
                                .jfont(12, .medium)
                                .foregroundStyle(Theme.text)
                                .lineLimit(1)
                            if h >= 34 {
                                Text("\(clockText12(b.start))–\(clockText12(b.end))")
                                    .jfont(11)
                                    .foregroundStyle(Theme.textDim)
                                    .lineLimit(1)
                            }
                            if b.warnDue {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .jfont(10)
                                    .foregroundStyle(Theme.amber)
                                    .help("Terminaría después de su hora de vencimiento")
                            }
                        }
                        .padding(.horizontal, 10)
                        .frame(maxWidth: .infinity, minHeight: h, maxHeight: h, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.cyan.opacity(0.07)))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(Theme.cyan.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        )
                        .padding(.leading, gutter)
                        .offset(y: y(b.start))
                    }

                    // Línea de "ahora"
                    if showNow {
                        HStack(spacing: 0) {
                            Circle().fill(Theme.red).frame(width: 8, height: 8)
                            Rectangle().fill(Theme.red).frame(height: 2)
                        }
                        .padding(.leading, gutter - 6)
                        .offset(y: nowY - 4)
                    }

                    // Punto de partida del desplazamiento: una hora antes de "ahora", sobre una línea de hora.
                    VStack(spacing: 0) {
                        Color.clear.frame(width: 1, height: showNow ? max(0, CGFloat(floor(hourValue(now)) - 2 - lo) * hourHeight - 8) : 0)
                        Color.clear.frame(width: 1, height: 1).id("anchor")
                    }
                }
                .frame(height: total, alignment: .topLeading)
                .padding(.horizontal, 22)
                .padding(.top, 16)
            }
            .task(id: calendar.events.count) {
                // Espera a que la línea de tiempo esté medida y baja hasta una hora antes de "ahora".
                try? await Task.sleep(nanoseconds: 500_000_000)
                proxy.scrollTo("anchor", anchor: .top)
            }
        }
    }
}
