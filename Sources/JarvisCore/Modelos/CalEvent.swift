import Foundation

/// Un evento del calendario (de cualquier cuenta agregada al Calendario del Mac, p. ej. Google).
public struct CalEvent: Identifiable, Hashable {
    public let id: String
    public let title: String
    public let start: Date
    public let end: Date
    public let allDay: Bool
    public let calendar: String

    public init(id: String, title: String, start: Date, end: Date, allDay: Bool, calendar: String) {
        self.id = id; self.title = title; self.start = start; self.end = end; self.allDay = allDay; self.calendar = calendar
    }
}

public enum CalendarAccess: Equatable {
    case unknown
    case granted
    case denied
}
