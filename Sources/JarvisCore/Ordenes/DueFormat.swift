import Foundation

/// Formato único para las fechas de vencimiento que viajan entre la app y el escritor de Recordatorios:
/// «2026-11-16 08:00», hora local, siempre con el mismo formato sin importar el idioma del Mac.
public enum DueFormat {
    public static func parse(_ s: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.date(from: s)
    }

    public static func string(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.string(from: d)
    }
}
