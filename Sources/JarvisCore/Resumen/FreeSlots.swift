import Foundation

/// Huecos libres de un día: es una cuenta, no la hace el modelo.
public enum FreeSlots {
    public struct Slot: Hashable {
        public let start: Date
        public let end: Date
        public var minutes: Int { Int(end.timeIntervalSince(start) / 60) }
        public init(start: Date, end: Date) { self.start = start; self.end = end }
    }

    /// Huecos de al menos `minMinutes` entre `dayStartHour` y `dayEndHour`, a partir de `now`.
    /// Los eventos de todo el día (cumpleaños, festivos) no ocupan horas.
    public static func compute(events: [CalEvent], day: Date, now: Date,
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
