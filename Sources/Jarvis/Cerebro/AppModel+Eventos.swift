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
