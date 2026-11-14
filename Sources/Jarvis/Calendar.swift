import EventKit
import Foundation

/// Un evento del calendario (de cualquier cuenta agregada al Calendario del Mac, p. ej. Google).
struct CalEvent: Identifiable, Hashable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let allDay: Bool
    let calendar: String
}

enum CalendarAccess: Equatable {
    case unknown
    case granted
    case denied
}

/// Lee los eventos de un día con EventKit. Solo lectura: Jarvis nunca escribe en el calendario.
@MainActor
final class CalendarStore: ObservableObject {
    @Published var events: [CalEvent] = []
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

    /// Carga los eventos del día indicado (por defecto, hoy).
    func load(for day: Date = Date()) async {
        guard await requestAccess() else {
            access = .denied
            events = []
            return
        }
        access = .granted
        let cal = Calendar.current
        let start = cal.startOfDay(for: day)
        let end = cal.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)
        let calendars = store.calendars(for: .event)
        calendarNames = calendars.map { $0.title }
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: calendars)
        events = store.events(matching: predicate)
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
    }
}

/// Huecos libres de un día: es una cuenta, no la hace el modelo.
enum FreeSlots {
    struct Slot: Hashable {
        let start: Date
        let end: Date
        var minutes: Int { Int(end.timeIntervalSince(start) / 60) }
    }

    /// Huecos de al menos `minMinutes` entre `dayStartHour` y `dayEndHour`, a partir de `now`.
    /// Los eventos de todo el día (cumpleaños, festivos) no ocupan horas.
    static func compute(events: [CalEvent], day: Date, now: Date,
                        dayStartHour: Int = 8, dayEndHour: Int = 21, minMinutes: Int = 30) -> [Slot] {
        let cal = Calendar.current
        guard let open = cal.date(bySettingHour: dayStartHour, minute: 0, second: 0, of: day),
              let close = cal.date(bySettingHour: dayEndHour, minute: 0, second: 0, of: day) else { return [] }
        var cursor = cal.isDate(day, inSameDayAs: now) ? max(open, now) : open
        guard cursor < close else { return [] }

        let busy = events.filter { !$0.allDay }.sorted { $0.start < $1.start }
        var slots: [Slot] = []
        for ev in busy {
            if ev.end <= cursor { continue }
            if ev.start > cursor {
                let s = Slot(start: cursor, end: min(ev.start, close))
                if s.minutes >= minMinutes { slots.append(s) }
            }
            cursor = max(cursor, ev.end)
            if cursor >= close { break }
        }
        if cursor < close {
            let s = Slot(start: cursor, end: close)
            if s.minutes >= minMinutes { slots.append(s) }
        }
        return slots
    }
}
