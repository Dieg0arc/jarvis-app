import Foundation
import JarvisCore

extension AppModel {
    /// La tarjeta «Crear evento en el Calendario»: nada se guarda hasta que pulses Confirmar. Avisa si se cruza con algo que ya tienes.
    func proposeEvent(_ d: EventDraft) -> Proposal {
        let cal = Calendar.current
        let minutes: (Date) -> Int = { cal.component(.hour, from: $0) * 60 + cal.component(.minute, from: $0) }
        let clashes = calendar.week.filter { !$0.allDay && $0.start < d.end && $0.end > d.start }
        let clash = clashes.first.map { e in
            "se cruza con «\(e.title)» (\(SpokenTime.say(rangeFrom: minutes(e.start), to: minutes(e.end))))."
        }
        return .event(d, clash: clash)
    }

    /// «Mañana no voy al gym»: busca ese evento en tu agenda de ese día. Uno solo → tarjeta «Quitar solo ese día» (con tu clic);
    /// varios → pregunta cuál; ninguno → lo dice y cuenta qué sí tiene ese día. Nada se quita sin el clic.
    func removalReply(_ original: RemovalRequest) async -> (text: String?, card: Proposal?) {
        await calendar.load()
        let cal = Calendar.current
        var r = original
        // Después de medianoche «mañana» ya es otro día, pero para ti sigue siendo «mañana» el que viene al dormir: si el gym no está
        // en ese día pero sí en el anterior (el de hoy, de madrugada), se usa ese. La tarjeta dice la fecha exacta.
        if cal.component(.hour, from: Clock.now) < 5, EventTalk.match(r, events: calendar.week).isEmpty,
           let before = cal.date(byAdding: .day, value: -1, to: r.day),
           !EventTalk.match(RemovalRequest(day: before, words: r.words), events: calendar.week).isEmpty {
            r = RemovalRequest(day: before, words: r.words)
        }
        let day = Proposal.day(r.day, now: Clock.now)
        let minutes: (Date) -> Int = { cal.component(.hour, from: $0) * 60 + cal.component(.minute, from: $0) }
        let hits = EventTalk.match(r, events: calendar.week)
        func list(_ es: [CalEvent]) -> String {
            es.map { "«\($0.title)» (\(SpokenTime.say(rangeFrom: minutes($0.start), to: minutes($0.end))))" }.joined(separator: ", ")
        }
        if hits.count == 1 { return (nil, .removeEvent(hits[0])) }
        if hits.count > 1 { return ("¿Cuál quiere quitar \(day), señor? Tiene: \(list(hits)). Dígame el nombre completo.", nil) }
        let all = EventTalk.events(on: r.day, in: calendar.week)
        return (all.isEmpty ? "No veo nada en su agenda para \(day), señor."
                            : "No encuentro eso en su agenda de \(day), señor. Tiene: \(list(all)).", nil)
    }

    /// Al pulsar Confirmar en «Quitar solo ese día».
    func confirmRemoval(_ p: Proposal, done: @escaping (Bool, String) -> Void) {
        guard let start = p.start else { done(false, "Falta el día del evento."); return }
        if ProjectLauncher.simulated {                       // autopruebas: no se toca tu calendario real
            RoutineConfig.abiertoEnPruebas.append("quitar:\(p.title ?? "")")
            done(true, "Quitado de ese día (simulado)")
            return
        }
        let id = p.rid
        Task { @MainActor [weak self] in
            guard let self else { return }
            let r = await self.calendar.removeOccurrence(id: id, start: start)
            done(r.ok, r.text)
        }
    }

    /// Al pulsar Confirmar en una tarjeta de evento: se crea en el Calendario (solo AGREGA; nunca borra ni cambia nada).
    func confirmEvent(_ p: Proposal, done: @escaping (Bool, String) -> Void) {
        guard let start = p.start, let end = p.end else { done(false, "Falta la hora del evento."); return }
        let draft = EventDraft(title: p.title ?? "Evento", start: start, end: end)
        if ProjectLauncher.simulated {                       // autopruebas: no se toca tu calendario real
            RoutineConfig.abiertoEnPruebas.append("evento:\(draft.title)")
            done(true, "Evento creado (simulado)")
            return
        }
        Task { @MainActor [weak self] in
            guard let self else { return }
            let r = await self.calendar.createEvent(draft)
            done(r.ok, r.text)
        }
    }
}
