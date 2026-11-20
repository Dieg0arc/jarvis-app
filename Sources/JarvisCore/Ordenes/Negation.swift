import Foundation

/// «No quiero que pongas mi playlist y necesito que programes una reunión»: lo que NIEGAS no se hace, y lo demás sí.
///
/// Por qué existe: el router buscaba palabras sueltas («playlist» + «quiero») y no entendía el «no» de delante, así que hacía
/// justo lo contrario de lo que pedías. Aquí se parte la frase en trozos, se descartan los trozos que niegan algo («no quiero…»,
/// «no pongas…», «sin…», «nada de…») y el router decide con lo que queda. Puro: solo Foundation.
public enum Negation {
    public enum Result: Equatable, Sendable {
        /// No hay nada negado: la frase se atiende tal cual.
        case unchanged
        /// Había algo negado y algo que sí quieres: se atiende solo esto.
        case kept(String)
        /// Solo dijiste que NO a algo que Jarvis hace («no quiero la playlist»): no se hace y se acepta.
        case dropped
    }

    /// Dónde se parte la frase: signos, «pero», «sino», y «y / además / luego…» cuando lo que sigue es un pedido nuevo.
    private static let splitter: NSRegularExpression? = {
        let starts = "necesito|quiero|programa|programame|programemos|programes|agenda|agendame|agendemos|anota|anotame|abre|abreme|pon|ponme|crea|creame|agrega|agregame|dime|hazme|haz|recuerdame|recu[eé]rdame|ejecuta|reproduce|manda|env[ií]a|busca|llama|ay[uú]dame|por favor|jarvis|ahora|mejor|tambi[eé]n"
        return try? NSRegularExpression(
            pattern: #"[,;.!?\n]+|\s+(?:pero|sino|aunque)\s+|\s+(?:y|e|adem[aá]s|luego|entonces|despu[eé]s)\s+(?=(?:"# + starts + #")\b)"#,
            options: [.caseInsensitive])
    }()

    /// Palabras que, tras «no», niegan un pedido o un deseo (subjuntivo: «no pongas», «no abras»…).
    private static let denied: Set<String> = [
        "quiero", "necesito", "deseo", "quisiera", "pongas", "ponga", "reproduzcas", "reproduzca", "toques", "toque", "abras", "abra",
        "enciendas", "ejecutes", "corras", "crees", "agendes", "programes", "anotes", "agregues", "apuntes", "mandes", "envies",
        "llames", "busques", "hagas", "cambies", "muevas", "cierres", "apagues", "inicies", "arranques", "lances", "compres", "reserves",
        "pidas", "dejes", "sigas", "digas", "cuentes", "leas", "muestres",
    ]
    private static let lead: Set<String> = ["jarvis", "oye", "mira", "ya", "mejor", "senor", "entonces", "pues", "y", "bueno"]

    /// Cosas que Jarvis sabe hacer: solo si lo negado habla de eso, la frase entera se acepta como «entendido, no lo hago».
    private static let actionable: [String] = [
        "playlist", "musica", "spotify", "cancion", "reproduc", "pong", "abr", "ejecut", "corr", "tarea", "recordatorio", "reunion",
        "evento", "cita", "agenda", "calendario", "novedades", "noticias", "universidad", "moodle", "proyecto", "programa", "gym", "gimnasio",
    ]

    static func words(_ s: String) -> [String] { MorningRoutine.words(s) }

    /// ¿Este trozo dice «no» a algo? «no quiero…», «no pongas…», «sin música», «nada de música», «ya no quiero…».
    static func isNegated(_ clause: String) -> Bool {
        var w = words(clause)
        while let f = w.first, lead.contains(f) { w.removeFirst() }
        guard let first = w.first else { return false }
        if first == "sin" || (first == "nada" && w.dropFirst().first == "de") { return w.count >= 2 }
        guard first == "no", w.count >= 2 else { return false }
        return denied.contains(w[1])
    }

    /// Un trozo que es solo «no» (la corrección de lo anterior): se quita si queda algo más.
    static func isBareNo(_ clause: String) -> Bool { words(clause) == ["no"] }

    static func clauses(of text: String) -> [String] {
        guard let re = splitter else { return [text] }
        var parts: [String] = []
        var last = text.startIndex
        for m in re.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let r = Range(m.range, in: text) else { continue }
            parts.append(String(text[last..<r.lowerBound]))
            last = r.upperBound
        }
        parts.append(String(text[last...]))
        return parts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    public static func strip(_ text: String) -> Result {
        let parts = clauses(of: text)
        guard parts.contains(where: isNegated) else { return .unchanged }
        let kept = parts.filter { !isNegated($0) && !isBareNo($0) }
        if kept.isEmpty {
            // Solo negó algo: si era algo que Jarvis hace, se acepta; si no («no quiero estudiar hoy»), es charla normal.
            let f = " " + words(text).joined(separator: " ")
            return actionable.contains(where: { f.contains($0) }) ? .dropped : .unchanged
        }
        var out = kept.joined(separator: ". ")
        if text.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("?"), !out.hasSuffix("?") { out += "?" }
        return .kept(out)
    }
}
