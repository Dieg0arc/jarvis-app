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
