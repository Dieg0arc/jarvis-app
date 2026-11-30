import Foundation

/// «Quiero iniciar con el módulo de inversiones»: Diego escoge con qué tarea suya empieza. Jarvis solo lo CONFIRMA
/// (decisión de Diego, 21-nov-2026: «solo confirmar»): no abre nada, no escribe en Recordatorios y no se lo pasa al modelo,
/// que se inventaba el resto. Si en la misma frase pidió otra cosa («y pon mi playlist»), eso sigue su camino normal.
/// Puro: solo Foundation.
public enum StartPick {
    private static let starters = [
        "quiero iniciar con", "quiero empezar con", "quiero comenzar con", "iniciar con", "empezar con", "comenzar con",
        "iniciemos con", "empecemos con", "empezamos con", "comencemos con", "arranquemos con", "arrancar con",
        "voy a iniciar con", "voy a empezar con", "voy a comenzar con", "inicio con", "empiezo con", "comienzo con",
        "iniciar por", "empezar por", "empecemos por", "prefiero empezar por", "prefiero iniciar con", "prefiero empezar con",
    ]

    /// La tarea pendiente con la que dijo que empieza, o nil. Hace falta una frase de «empezar con» y que lo que viene
    /// después nombre la tarea (todas sus palabras importantes, o al menos dos).
    public static func task(in text: String, among titles: [String]) -> String? {
        let t = " " + ProjectBook.words(text).joined(separator: " ") + " "
        // La frase de «empezar con» que aparezca más a la izquierda: lo que sigue es lo que escogió.
        var found: Range<String.Index>?
        for s in starters {
            guard let r = t.range(of: " \(s) ") else { continue }
            if found == nil || r.lowerBound < found!.lowerBound { found = r }
        }
        guard let start = found else { return nil }
        let rest = Set(t[start.upperBound...].split(separator: " ").map(String.init))
        var best: (title: String, score: Double)?
        for title in titles {
            let words = ProjectBook.words(title).filter { $0.count >= 4 }
            guard !words.isEmpty else { continue }
            let hits = words.filter { rest.contains($0) }.count
            guard hits >= min(2, words.count) else { continue }
            let score = Double(hits) / Double(words.count)
            if score >= 0.6, score > (best?.score ?? 0) { best = (title, score) }
        }
        return best?.title
    }

    public static func confirmation(_ title: String) -> String { "Perfecto, señor. Empezamos con «\(title)»." }
}
