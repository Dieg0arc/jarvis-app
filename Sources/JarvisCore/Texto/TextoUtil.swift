import Foundation

// MARK: - Utilidades de texto

public func greetingText(_ d: Date) -> String {
    let h = Calendar.current.component(.hour, from: d)
    if h < 5 { return "Buenas noches" }       // de madrugada (0:00–4:59) todavía es de noche
    if h < 12 { return "Buenos días" }
    if h < 19 { return "Buenas tardes" }
    return "Buenas noches"
}

public func spanishDate(_ d: Date) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "es_ES")
    f.dateFormat = "EEEE, d 'de' MMMM"
    let s = f.string(from: d)
    return s.prefix(1).uppercased() + s.dropFirst()
}

public func clockText(_ d: Date) -> String {
    let f = DateFormatter()
    f.dateFormat = "HH:mm"
    return f.string(from: d)
}

/// La hora como se lee en pantalla, igual que en la columna de Jarvis: «6:45 am», «12 pm», «5:30 pm».
public func clockText12(_ d: Date, calendar cal: Calendar = .current) -> String {
    LifeBook.at(cal.component(.hour, from: d) * 60 + cal.component(.minute, from: d))
}

public func shortDay(_ d: Date) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "es_ES")
    f.dateFormat = "d MMM"
    return f.string(from: d)
}

public func markdown(_ s: String) -> AttributedString {
    let opts = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
    return (try? AttributedString(markdown: s, options: opts)) ?? AttributedString(s)
}
