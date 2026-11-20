import EventKit
import Foundation
import JarvisCore

/// Lee los eventos de un día con EventKit. Solo escribe DOS cosas, y solo cuando confirmas su tarjeta: crear un evento nuevo
/// (`createEvent`) y quitar UNA ocurrencia de un evento (`removeOccurrence`, solo ese día). No cambia ni borra nada más.
@MainActor
final class CalendarStore: ObservableObject {
    @Published var events: [CalEvent] = []
    /// Hoy y los 6 días siguientes (para «¿qué clases tengo mañana?»). `events` es solo el día de `load(for:)`.
    @Published var week: [CalEvent] = []
    @Published var access: CalendarAccess = .unknown
    @Published var calendarNames: [String] = []

    private let store = EKEventStore()

    private func requestAccess() async -> Bool {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess:
            return true
        case .notDetermined:
            return (try? await store.requestFullAccessToEvents()) ?? false
        default:
            return false
        }
    }

    /// Crea un evento NUEVO en el calendario por defecto. Solo se llama con el clic de Diego en la tarjeta. Solo agrega: nunca borra
    /// ni modifica lo que ya hay. Después recarga la agenda para que se vea al instante.
    func createEvent(_ d: EventDraft) async -> (ok: Bool, text: String) {
        guard await requestAccess() else { return (false, "No tengo permiso para escribir en su Calendario.") }
        guard let target = store.defaultCalendarForNewEvents, target.allowsContentModifications else {
            return (false, "No encontré un calendario donde pueda guardarlo.")
        }
        let ev = EKEvent(eventStore: store)
        ev.title = d.title
        ev.startDate = d.start
        ev.endDate = d.end
        ev.calendar = target
        do { try store.save(ev, span: .thisEvent) } catch { return (false, "No se pudo guardar: \(error.localizedDescription)") }
        await load()
        return (true, "Evento creado en «\(target.title)»")
    }

    /// Quita UNA sola ocurrencia de un evento (`span: .thisEvent`): si es una serie (el gym de todos los viernes), los demás días siguen
    /// igual. Solo se llama con el clic de Diego en la tarjeta «Quitar del Calendario solo ese día». Es lo único que Jarvis borra.
    func removeOccurrence(id: String, start: Date) async -> (ok: Bool, text: String) {
        guard await requestAccess() else { return (false, "No tengo permiso para cambiar su Calendario.") }
        let cal = Calendar.current
        let from = cal.startOfDay(for: start)
        guard let to = cal.date(byAdding: .day, value: 1, to: from) else { return (false, "No pude calcular el día.") }
        let found = store.events(matching: store.predicateForEvents(withStart: from, end: to, calendars: nil))
            .first { $0.eventIdentifier == id && abs($0.startDate.timeIntervalSince(start)) < 60 }
        guard let ev = found else { return (false, "No lo encontré (quizá ya lo quitó).") }
        guard ev.calendar.allowsContentModifications else { return (false, "Ese calendario no me deja cambiarlo (es de solo lectura).") }
        let name = ev.title ?? "Evento"
        do { try store.remove(ev, span: .thisEvent, commit: true) } catch { return (false, "No se pudo quitar: \(error.localizedDescription)") }
        await load()
        return (true, "Quité «\(name)» solo de ese día")
    }

    /// Carga los eventos del día indicado (por defecto, hoy).
    func load(for day: Date = Date()) async {
        guard await requestAccess() else {
            access = .denied
            events = []
            week = []
            return
        }
        access = .granted
        let cal = Calendar.current
        let start = cal.startOfDay(for: day)
        let end = cal.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)
        let calendars = store.calendars(for: .event)
        calendarNames = calendars.map { $0.title }
        let weekEnd = cal.date(byAdding: .day, value: 7, to: start) ?? end
        let predicate = store.predicateForEvents(withStart: start, end: weekEnd, calendars: calendars)
        let all = store.events(matching: predicate)
            .filter { ev in
                if ev.status == .canceled { return false }
                // Descarta lo que rechazaste.
                if let me = ev.attendees?.first(where: { $0.isCurrentUser }), me.participantStatus == .declined {
                    return false
                }
                return true
            }
            .sorted { $0.startDate < $1.startDate }
            .map { ev in
                let name = (ev.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                return CalEvent(id: ev.eventIdentifier ?? UUID().uuidString,
                                title: name.isEmpty ? "(sin título)" : name,
                                start: ev.startDate, end: ev.endDate, allDay: ev.isAllDay,
                                calendar: ev.calendar.title)
            }
        week = all
        events = all.filter { $0.start < end && $0.end > start }
    }
}
