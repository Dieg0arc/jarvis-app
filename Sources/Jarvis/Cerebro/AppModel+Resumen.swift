import Foundation
import JarvisCore

extension AppModel {
    private func dayKey(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: d)
    }

    /// La primera vez que abres la app cada día: resumen completo. Las demás veces, un saludo corto.
    func morning() async {
        guard !seeded else { return }
        seeded = true
        let key = "lastBriefingDay"
        let today = dayKey(Date())
        let forShot = ProcessInfo.processInfo.environment["JARVIS_SNAPSHOT"] != nil
        if !forShot && UserDefaults.standard.string(forKey: key) == today {
            seedGreeting()
            return
        }
        if !forShot { UserDefaults.standard.set(today, forKey: key) }
        // Además de escribirlo, Jarvis te lo CUENTA: saludo, tu día y la primera pregunta (como hacía Ultron).
        // No espera a la lectura completa de Recordatorios (a veces pasa de un minuto): da hasta 6 s a los datos frescos
        // y, si no llegan, habla con lo último que tenía guardado.
        if !forShot, ProcessInfo.processInfo.environment["JARVIS_SELFTEST"] == nil {
            Task { await spokenDayWhenReady() }
        }
        await runBriefing(waitForTasks: true)
    }

    private func spokenDayWhenReady() async {
        for _ in 0..<20 where tasks.loading { try? await Task.sleep(nanoseconds: 300_000_000) }
        await calendar.load()
        startSpokenDay()
    }

    /// Agenda + tareas al instante (sin modelo) y, aparte, el plan que redacta el modelo.
    func runBriefing(waitForTasks: Bool) async {
        guard !briefing else { return }
        briefing = true
        defer { briefing = false }

        let wait = ChatMessage(role: .assistant, text: "Preparando tu resumen del día…")
        chat.append(wait)
        if waitForTasks {
            for _ in 0..<1200 where tasks.loading { try? await Task.sleep(nanoseconds: 100_000_000) }
        }
        await calendar.load()
        let now = Clock.now
        let slots = FreeSlots.compute(events: calendar.events, day: now, now: now)
        let pending = tasks.tasks.filter { !$0.done }
        chat.removeAll { $0.id == wait.id }
        var text = Briefing.facts(now: now, tasks: pending, events: calendar.events,
                                  slots: slots, calendar: calendar.access)
        let plan = Briefing.plan(now: now, tasks: pending, slots: slots, calendarKnown: calendar.access == .granted)
        if !plan.text.isEmpty { text += "\n**Plan sugerido**\n" + plan.text }
        chat.append(ChatMessage(role: .assistant, text: text))
    }

    private func seedGreeting() {
        let n = tasks.tasks.filter { !$0.done }.count
        let extra = n == 0 ? "No tiene tareas pendientes." : (n == 1 ? "Tiene 1 tarea pendiente." : "Tiene \(n) tareas pendientes.")
        chat.append(ChatMessage(role: .assistant, text: "\(greetingText(Date())), señor. \(extra) ¿En qué le ayudo?"))
    }
}
