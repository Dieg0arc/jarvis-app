import Foundation

// MARK: - Detección de intención (sin usar el modelo)

public enum Intent {
    public static func fold(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_ES"))
    }

    private static let deleteWords = [
        "borra", "borrar", "elimina", "eliminar", "suprime", "quita la tarea", "quitar la tarea",
    ]

    /// Verbos que piden un cambio por sí solos.
    private static let commandWords = [
        "recuerdame", "recuerda me", "recordarme", "creame", " crea ", " crear ", "agrega", "agregar",
        "anade", "anadir", "nueva tarea", "apunta", "anota", " marca ", " marcar ", "marcalo", "marcala",
        " completa ", " completar ", " termina ", " terminar ", "ya termine", "ya hice", "ya acabe",
        "ya complete", " cambia ", " cambiar ", "cambialo", "cambiala", "mueve", "muevelo", "muevela",
        " mover ", "pospon", "edita", " editar ", "renombra", "ponle", "ponlo", "ponla", "pon la ",
        "pon el ", "pon prioridad", "modifica", "corrige", "actualiza la tarea",
        " poner ", "ponerla", "ponerlo", "pasala", "pasalo", "hazla", "hazlo", "convierte", "subele", "bajale",
        // Raíces: cubren "agrega", "agregues", "agregar", "añádeme"… tal como se hable.
        "agreg", "anad", "apunt", "anot", "recuerd", "agendame", "agendar", "programame", "hazme una tarea",
        "registra", "guarda una tarea", "ingresa", "me haces una tarea", "haz una tarea", "una tarea para", "una tarea que",
    ]

    /// Frases con las que el modelo afirma haber cambiado algo. En charla libre nada se escribe,
    /// así que una afirmación así es falsa y no se muestra.
    private static let claimWords = [
        "he actualizado", "he marcado", "he creado", "he agregado", "he anadido", "he cambiado",
        "he modificado", "he completado", "he editado", "ya marque", "ya cambie", "ya cree", "ya actualice",
        "ha sido actualizada", "ha sido marcada", "ha sido creada",
        // Afirmar que ya se hizo algo de verdad (Claude, comandos, apps): en charla libre nada de eso ocurre.
        "le he encargado", "he encargado", "le encargue", "le he pedido a claude", "le pedi a claude", "he ejecutado", "he abierto", "he iniciado",
        "he lanzado", "he realizado", "ya lo ejecute", "ya lo abri", "ya lo hice", "ya esta hecho", "ya lo envie", "he enviado", "he sincronizado",
        // El error real del 19-nov: «Estoy creando el evento Aeropuerto» / «está programado para mañana» sin haber creado nada.
        "estoy creando", "estoy agregando", "estoy programando", "estoy agendando", "estoy anotando", "estoy guardando", "estoy abriendo",
        "esta programado", "esta agendado", "esta creado", "ha sido programado", "ha sido agendado", "ha sido creado", "quedo programado",
        "quedo agendado", "he programado", "he agendado", "ya programe", "ya agende", "lo programe", "lo agende", "ya lo programe", "ya lo agende",
        "lo he creado", "lo he agregado", "lo he programado", "evento creado", "evento agregado", "listo, el evento",
        "ya quite", "ya lo quite", "lo quite", "he quitado", "he borrado", "he eliminado", "ya lo borre", "ya lo elimine", "ya cancele",
        "he cancelado", "lo cancele", "quedo cancelado", "ha sido cancelado", "ha sido eliminado", "ha sido borrado", "estoy quitando",
        "estoy borrando", "estoy eliminando", "estoy cancelando",
    ]

    public static func claimsAction(_ reply: String) -> Bool {
        let t = fold(reply)
        return claimWords.contains { t.contains($0) }
    }

    /// Frases que solo son una orden si acabas de tocar una tarea ("perdón, para hoy a las 4:37").
    private static let followUpWords = [
        "urgente", "importante", "para hoy", "para manana", "perdon", "mejor para", "en realidad", "a las ",
    ]

    private static let questionStarts = [
        "cual", "cuales", "que ", "cuanto", "cuantas", "cuantos", "como ", "donde", "cuando", "quien",
        "por que", "para que",
    ]

    private static let politeRequests = [
        "puedes", "podrias", "podria", "me ayudas", "quiero que", "necesito que",
    ]

    public static func isQuestion(_ text: String) -> Bool {
        let t = fold(text).trimmingCharacters(in: .whitespacesAndNewlines)
        if t.contains("?") || t.hasPrefix("¿") { return true }
        return questionStarts.contains { t.hasPrefix($0) }
    }

    private static let briefingPhrases = [
        "resumen del dia", "resumen de hoy", "plan del dia", "plan de hoy", "plan para hoy",
        "que tengo hoy", "que tengo para hoy", "que hago hoy", "que debo hacer hoy", "mi agenda de hoy",
    ]

    /// Pide el resumen del día (agenda + tareas + plan).
    public static func isBriefing(_ text: String) -> Bool {
        let t = fold(text)
        return briefingPhrases.contains { t.contains($0) }
    }

    private static let tomorrowPhrases = [
        "que tengo manana", "que tengo para manana", "que hago manana", "que debo hacer manana", "mi agenda de manana", "que hay manana",
        "que tengo en la agenda manana", "que tengo en mi agenda manana", "que tengo en el calendario manana", "que tengo en mi calendario manana",
    ]

    /// «¿Qué tengo mañana?»: el día de mañana en la agenda.
    public static func isTomorrowBriefing(_ text: String) -> Bool {
        let t = fold(text)
        return tomorrowPhrases.contains { t.contains($0) }
    }

    public static func isDelete(_ text: String) -> Bool {
        let t = " " + fold(text) + " "
        return deleteWords.contains { t.contains($0) }
    }

    /// `hasRecentContext`: se tocó una tarea hace poco, así que una corrección sin nombre se refiere a ella.
    public static func isCommand(_ text: String, hasRecentContext: Bool = false) -> Bool {
        let t = " " + fold(text) + " "
        if commandWords.contains(where: { t.contains($0) }) {
            // Una pregunta no es una orden, salvo que sea una petición educada ("¿puedes marcar…?").
            if isQuestion(text) && !politeRequests.contains(where: { t.contains($0) }) { return false }
            return true
        }
        guard hasRecentContext, !isQuestion(text) else { return false }
        return followUpWords.contains { t.contains($0) }
    }
}

// MARK: - Tiempos relativos ("dentro de cinco minutos")

extension Intent {
    private static let numberWords: [String: Int] = [
        "un": 1, "uno": 1, "una": 1, "dos": 2, "tres": 3, "cuatro": 4, "cinco": 5, "seis": 6, "siete": 7,
        "ocho": 8, "nueve": 9, "diez": 10, "once": 11, "doce": 12, "trece": 13, "catorce": 14, "quince": 15,
        "dieciseis": 16, "diecisiete": 17, "dieciocho": 18, "diecinueve": 19, "veinte": 20, "veinticinco": 25,
        "treinta": 30, "cuarenta": 40, "cincuenta": 50, "sesenta": 60,
    ]

    static func number(_ raw: String) -> Int? {
        let t = raw.trimmingCharacters(in: .whitespaces)
        if let n = Int(t) { return n }
        if let n = numberWords[t] { return n }
        let parts = t.components(separatedBy: " y ")      // "cuarenta y cinco"
        if parts.count == 2, let a = numberWords[parts[0]], let b = numberWords[parts[1]], a % 10 == 0, b < 10 { return a + b }
        return nil
    }

    /// "dentro de cinco minutos", "en 2 horas", "en media hora" → fecha exacta "AAAA-MM-DD HH:MM".
    /// El cálculo lo hace el código, no el modelo (los modelos pequeños se equivocan sumando).
    public static func relativeDue(_ text: String, now: Date) -> String? {
        let t = fold(text).lowercased()
        var minutes: Int?
        if t.contains("media hora") && (t.contains("dentro de") || t.contains(" en media")) {
            minutes = 30
        } else if let re = try? NSRegularExpression(pattern: #"(?:dentro de|de aqui a|en)\s+([a-z0-9]+(?: y [a-z]+)?)\s+(minutos?|min|horas?)\b"#),
                  let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)),
                  let r1 = Range(m.range(at: 1), in: t), let r2 = Range(m.range(at: 2), in: t),
                  let n = number(String(t[r1])) {
            minutes = String(t[r2]).hasPrefix("h") ? n * 60 : n
        }
        guard let mins = minutes, mins > 0, mins <= 24 * 60,
              let d = Calendar.current.date(byAdding: .minute, value: mins, to: now) else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.string(from: d)
    }
}
