import Foundation

// MARK: - Utilidades de texto

public func greetingText(_ d: Date) -> String {
    let h = Calendar.current.component(.hour, from: d)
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
