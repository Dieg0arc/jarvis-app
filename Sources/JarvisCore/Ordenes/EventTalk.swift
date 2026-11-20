import Foundation

/// Un evento del Calendario que Jarvis entendió y espera que confirmes con un clic.
public struct EventDraft: Equatable, Sendable {
    public var title: String
    public var start: Date
    public var end: Date

    public init(title: String, start: Date, end: Date) {
        self.title = title; self.start = start; self.end = end
    }
}

/// Quitar algo de UN día: el día y las palabras que dijiste para reconocerlo («gym»).
public struct RemovalRequest: Equatable, Sendable {
    public let day: Date
    public let words: [String]
    public init(day: Date, words: [String]) { self.day = day; self.words = words }
}

/// «Necesito que crees un evento en mi calendario para mañana de nueve a 10 de la mañana que se llame aeropuerto».
///
/// Lo entiende el CÓDIGO (día, hora de inicio y de fin, nombre), no el modelo: un modelo pequeño inventa («Estoy creando el evento
/// Aeropuerto» sin haber creado nada). Si falta el día o la hora, pregunta; nunca adivina. Puro: solo Foundation.
public enum EventTalk {
    public enum Result: Equatable, Sendable {
        case draft(EventDraft)
        /// Pidió un evento pero falta algo: lo que Jarvis le pregunta.
        case needsInfo(String)
    }

    private static let nouns: [String: String] = [
        "evento": "Evento", "eventos": "Evento", "reunion": "Reunión", "reuniones": "Reunión", "salida": "Salida", "salidas": "Salida",
        "cita": "Cita", "citas": "Cita", "compromiso": "Compromiso", "compromisos": "Compromiso",
    ]

    static func isEventVerb(_ w: String) -> Bool {
        w.hasPrefix("agreg") || w.hasPrefix("anad") || w.hasPrefix("program") || w.hasPrefix("agend") || w.hasPrefix("registr")
            || w.hasPrefix("ingres") || w.hasPrefix("inclu")
            || ["crea", "crear", "creame", "crees", "cree", "creemos", "pon", "ponme", "pongas", "poner", "pone", "mete", "metele",
                "hazme", "haz", "hagas"].contains(w)
    }

    /// ¿Pide crear algo en el calendario? Verbo de crear + (un evento / reunión / salida / cita, o «el calendario»). Una tarea o un
    /// recordatorio NO es un evento: «anota…» y «recuérdame…» siguen siendo tareas salvo que digas «evento» o «calendario».
    public static func asks(_ words: [String]) -> Bool {
        guard words.contains(where: isEventVerb) else { return false }
        if words.contains("tarea") || words.contains("tareas") || words.contains("recordatorio") || words.contains("recordatorios") { return false }
        let hasNoun = words.contains(where: { nouns[$0] != nil })
        let otherVerb = words.contains { isEventVerb($0) && $0 != "agenda" }
        let hasCalendar = words.contains("calendario") || (words.contains("agenda") && otherVerb)
        guard hasNoun || hasCalendar else { return false }
        let taskVerb = words.contains { ["anota", "anotar", "anotame", "apunta", "apuntar", "apuntame", "recuerdame", "recordarme"].contains($0) }
        if taskVerb, !words.contains("evento"), !words.contains("calendario") { return false }
        return true
    }

    // MARK: Entender el pedido

    private static let hourToken = #"(\d{1,2}|una|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce)"#
    private static let periodToken = #"(am|pm|a\.\s?m\.|p\.\s?m\.|de la manana|de la tarde|de la noche|del mediodia|de la madrugada)"#
    private static let side = #"(?:las?\s+)?"# + hourToken + #"(?::(\d{2}))?(?:\s+y\s+(media|cuarto))?(?:\s*"# + periodToken + #")?"#
    private static let rangeRegex = try? NSRegularExpression(pattern: #"\bde(?:sde)?\s+"# + side + #"\s+(?:a|hasta)\s+"# + side + #"(?![\d:])"#)
    private static let singleRegex = try? NSRegularExpression(pattern: #"\ba\s+(?:las?|la)\s+"# + hourToken + #"(?::(\d{2}))?(?:\s+y\s+(media|cuarto))?(?:\s*"# + periodToken + #")?"#)

    private static let months = ["enero": 1, "febrero": 2, "marzo": 3, "abril": 4, "mayo": 5, "junio": 6, "julio": 7, "agosto": 8,
                                 "septiembre": 9, "setiembre": 9, "octubre": 10, "noviembre": 11, "diciembre": 12]

    private static func group(_ m: NSTextCheckingResult, _ i: Int, in s: String) -> String? {
        let r = m.range(at: i)
        return r.location == NSNotFound ? nil : Range(r, in: s).map { String(s[$0]) }
    }

    /// Día: «mañana», «el viernes», «el 25 de noviembre».
    public static func day(_ text: String, now: Date, calendar cal: Calendar = .current) -> Date? {
        // Una fecha escrita («mañana 20 de noviembre») manda sobre «mañana»: después de medianoche «mañana» ya es otro día.
        let f = Intent.fold(text).lowercased()
        guard let re = try? NSRegularExpression(pattern: #"\b(\d{1,2})\s+de\s+(enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|setiembre|octubre|noviembre|diciembre)\b"#),
              let m = re.firstMatch(in: f, range: NSRange(f.startIndex..., in: f)),
              let d = group(m, 1, in: f).flatMap({ Int($0) }), let mo = group(m, 2, in: f).flatMap({ months[$0] }) else { return Intent.namedDay(text, now: now) }
        var comps = DateComponents(year: cal.component(.year, from: now), month: mo, day: d)
        guard var date = cal.date(from: comps) else { return nil }
        if date < cal.startOfDay(for: now) { comps.year = (comps.year ?? 0) + 1; date = cal.date(from: comps) ?? date }
        return cal.startOfDay(for: date)
    }

    /// Hora (24 h) con su parte del día. Sin parte del día: 7–11 es de la mañana; 12 y 1–6 son de la tarde.
    private static func hour24(_ h: Int, period: String?) -> Int {
        let p = (period ?? "").replacingOccurrences(of: ".", with: "").replacingOccurrences(of: " ", with: "")
        switch p {
        case "pm", "delatarde", "delanoche": return h < 12 ? h + 12 : h
        case "am", "delamanana", "delamadrugada": return h == 12 ? 0 : h
        case "delmediodia": return 12
        default:
            if h >= 13 || h == 0 { return h }
            if (7...11).contains(h) { return h }
            return h == 12 ? 12 : h + 12
        }
    }

    private static func minutes(_ colon: String?, _ word: String?) -> Int {
        if let c = colon, let v = Int(c) { return v }
        return word == "media" ? 30 : word == "cuarto" ? 15 : 0
    }

    /// Cuándo empieza y cuándo termina (minutos desde la medianoche). Una sola hora dura una hora.
    static func times(_ text: String) -> (start: Int, end: Int)? {
        let f = Intent.fold(text).lowercased()
        let whole = NSRange(f.startIndex..., in: f)
        if let re = rangeRegex, let m = re.firstMatch(in: f, range: whole),
           let h1 = group(m, 1, in: f).flatMap({ Intent.number($0) }), let h2 = group(m, 5, in: f).flatMap({ Intent.number($0) }) {
            let m1 = minutes(group(m, 2, in: f), group(m, 3, in: f)), m2 = minutes(group(m, 6, in: f), group(m, 7, in: f))
            let p1 = group(m, 4, in: f), p2 = group(m, 8, in: f)
            let end = hour24(h2, period: p2 ?? p1) * 60 + m2
            var startH = hour24(h1, period: p1 ?? p2)
            // «de 11 a 1 de la tarde»: el comienzo no puede quedar después del final.
            if p1 == nil, startH * 60 + m1 >= end, startH >= 12 { startH -= 12 }
            let start = startH * 60 + m1
            guard start < end, start >= 0, end <= 24 * 60 else { return nil }
            return (start, end)
        }
        if let re = singleRegex, let m = re.firstMatch(in: f, range: whole), let h = group(m, 1, in: f).flatMap({ Intent.number($0) }) {
            let start = hour24(h, period: group(m, 4, in: f)) * 60 + minutes(group(m, 2, in: f), group(m, 3, in: f))
            guard start >= 0, start < 24 * 60 else { return nil }
            return (start, min(start + 60, 24 * 60))
        }
        return nil
    }

    private static let titleRegex = try? NSRegularExpression(
        pattern: #"(?:que se llame|que se llama|se llame|se llama|llamado|llamada|que diga|titulado|con el nombre de|con el nombre|de nombre)\s+[«"“]?(.+?)[»"”]?(?=\s+(?:en|al|a)\s+(?:mi|el|la)\s+(?:calendario|agenda)|\s+para\s+(?:hoy|ma[nñ]ana|pasado|el\s|este|esta)|\s+de(?:sde)?\s+(?:las?\s+)?(?:\d|una|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce)|\s+a\s+las?\s|\s+(?:hoy|ma[nñ]ana)\b|[,.;]|$)"#,
        options: [.caseInsensitive])
    private static let withRegex = try? NSRegularExpression(
        pattern: #"\b(reuni[oó]n|cita|salida|evento)\s+con\s+(.+?)(?=\s+(?:ma[nñ]ana|hoy|para|de|el|a|en)\b|[,.;]|$)"#, options: [.caseInsensitive])

    /// El nombre que dijiste («que se llame aeropuerto», «reunión con Juan»); si no dijo, el tipo de cosa («Salida», «Reunión»).
    static func title(_ text: String, words: [String]) -> String {
        let whole = NSRange(text.startIndex..., in: text)
        if let re = titleRegex, let m = re.firstMatch(in: text, range: whole), let t = group(m, 1, in: text) {
            let clean = t.trimmingCharacters(in: CharacterSet(charactersIn: " .,;:«»\"“”"))
            if !clean.isEmpty { return clean.prefix(1).uppercased() + clean.dropFirst() }
        }
        if let re = withRegex, let m = re.firstMatch(in: text, range: whole), let kind = group(m, 1, in: text), let who = group(m, 2, in: text) {
            let k = kind.prefix(1).uppercased() + kind.dropFirst().lowercased()
            return "\(k) con \(who.trimmingCharacters(in: .whitespaces))"
        }
        for w in words { if let n = nouns[w] { return n } }
        return "Evento"
    }

    // MARK: Quitar un evento de UN solo día («mañana no voy al gym», «quita el gym de mañana»)

    private static let removeVerbs: Set<String> = [
        "quita", "quitar", "quitame", "quitalo", "quitala", "borra", "borrar", "borrame", "borralo", "borrala", "elimina", "eliminar",
        "eliminalo", "eliminala", "cancela", "cancelar", "cancelame", "cancelalo", "cancelala", "saca", "sacar", "sacalo", "sacala",
        // Como se pide hablando: «necesito que lo borres», «que elimines el evento», «que quites el gym».
        "borre", "borres", "borremos", "elimine", "elimines", "eliminemos", "quite", "quites", "quitemos", "cancele", "canceles",
        "cancelemos", "saque", "saques", "borrarlo", "borrarla", "eliminarlo", "eliminarla", "quitarlo", "quitarla", "cancelarlo", "cancelarla",
    ]
    private static let removeStop: Set<String> = [
        "no", "voy", "ir", "iré", "ire", "asistir", "puedo", "el", "la", "los", "las", "al", "del", "de", "mi", "mis", "para", "en", "por", "favor",
        "hoy", "manana", "pasado", "lunes", "martes", "miercoles", "jueves", "viernes", "sabado", "domingo", "que", "quiero", "necesito",
        "jarvis", "dia", "solo", "ese", "este", "esa", "esta", "evento", "eventos", "agenda", "calendario", "senor", "pero", "demas",
        "otros", "ya", "me", "se", "lo", "un", "una", "con", "y", "o", "a", "tengo", "hay", "entonces", "bueno", "mejor", "dias", "futuros",
        "llama", "llame", "llamado", "llamada", "nombre", "tarea", "noviembre", "diciembre", "enero", "febrero", "marzo", "abril",
        "mayo", "junio", "julio", "agosto", "septiembre", "octubre",
    ]

    /// «Mañana no voy al gym» / «quita el gym de mañana» / «cancela la reunión del viernes»: quitar algo de UN día. Hace falta el día.
    public static func removal(_ text: String, now: Date, calendar cal: Calendar = .current) -> RemovalRequest? {
        let words = MorningRoutine.words(text)
        // «Borra la tarea…» es una tarea (no se puede). Pero «la tarea o bueno el calendario… bórralo» habla del calendario.
        let aboutCalendar = words.contains("calendario") || words.contains("evento") || words.contains("eventos")
        if !aboutCalendar, words.contains("tarea") || words.contains("tareas") || words.contains("recordatorio") || words.contains("recordatorios") { return nil }
        let spaced = " " + words.joined(separator: " ") + " "
        let wontGo = ["no voy a ir", "no voy a", "no voy al", "no voy a la", "no voy", "no puedo ir", "no voy a asistir", "no asistire"].contains { spaced.contains(" \($0) ") }
        guard words.contains(where: { removeVerbs.contains($0) }) || wontGo else { return nil }
        guard let day = day(text, now: now, calendar: cal) else { return nil }
        let key = words.filter { !removeVerbs.contains($0) && !removeStop.contains($0) && $0.count >= 3 && Int($0) == nil }
        guard !key.isEmpty else { return nil }
        return RemovalRequest(day: day, words: key)
    }

    /// Los eventos con hora de ese día, en orden.
    public static func events(on day: Date, in events: [CalEvent], calendar cal: Calendar = .current) -> [CalEvent] {
        let start = cal.startOfDay(for: day)
        guard let next = cal.date(byAdding: .day, value: 1, to: start) else { return [] }
        return events.filter { !$0.allDay && $0.start < next && $0.end > start }.sorted { $0.start < $1.start }
    }

    /// Los eventos de ese día cuyo nombre se parece a lo que dijiste («gym» → «Gym - Espaldiña»; «gimnasio» también).
    public static func match(_ request: RemovalRequest, events all: [CalEvent], calendar cal: Calendar = .current) -> [CalEvent] {
        let events = Self.events(on: request.day, in: all, calendar: cal)
        // «Jim», «gim»: así oye el dictado «gym».
        let gym = ["gym", "gimnasio"]
        let synonyms: [String: [String]] = [
            "gym": gym, "gimnasio": gym, "gimnasia": gym, "jim": gym, "gim": gym, "yim": gym, "yin": gym, "gin": gym,
            "entrenamiento": gym + ["entrenamiento"], "entreno": gym + ["entrenamiento"],
        ]
        func score(_ e: CalEvent) -> Int {
            let title = Intent.fold(e.title).lowercased()
            let titleWords = MorningRoutine.words(e.title)
            return request.words.filter { w in
                if (synonyms[w] ?? [w]).contains(where: { title.contains($0) }) { return true }
                // El dictado destroza los nombres («espaldilla» por «Espaldiña»): se tolera 1–2 letras de diferencia.
                guard w.count >= 5 else { return false }
                let tolerance = w.count >= 8 ? 2 : 1
                return titleWords.contains { $0.count >= 4 && distance($0, w) <= tolerance }
            }.count
        }
        let scored = events.map { ($0, score($0)) }.filter { $0.1 > 0 }
        guard let best = scored.map(\.1).max() else { return [] }
        return scored.filter { $0.1 == best }.map(\.0)       // «gym espaldilla» → solo «Gym - Espaldiña», no «Gym - Pechito»
    }

    /// Cuántas letras hay que cambiar para pasar de una palabra a otra (Levenshtein).
    static func distance(_ a: String, _ b: String) -> Int {
        let x = Array(a), y = Array(b)
        if x.isEmpty { return y.count }
        if y.isEmpty { return x.count }
        var prev = Array(0...y.count)
        for i in 1...x.count {
            var cur = [i] + Array(repeating: 0, count: y.count)
            for j in 1...y.count {
                cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (x[i - 1] == y[j - 1] ? 0 : 1))
            }
            prev = cur
        }
        return prev[y.count]
    }

    public static let askBoth = "¿Qué día y a qué hora, señor? Por ejemplo: «crea un evento mañana de 9 a 10 de la mañana que se llame aeropuerto»."
    public static let askDay = "¿Para qué día, señor? Por ejemplo: «mañana» o «el viernes»."
    public static let askTime = "¿A qué hora, señor? Por ejemplo: «de 9 a 10 de la mañana»."

    /// nil si no es un pedido de evento.
    public static func parse(_ text: String, now: Date, calendar cal: Calendar = .current) -> Result? {
        let words = MorningRoutine.words(text)
        guard asks(words) else { return nil }
        let day = day(text, now: now, calendar: cal)
        let t = times(text)
        switch (day, t) {
        case (nil, nil): return .needsInfo(askBoth)
        case (nil, _): return .needsInfo(askDay)
        case (_, nil): return .needsInfo(askTime)
        case let (d?, t?):
            guard let start = cal.date(byAdding: .minute, value: t.start, to: d),
                  let end = cal.date(byAdding: .minute, value: t.end, to: d) else { return .needsInfo(askTime) }
            return .draft(EventDraft(title: title(text, words: words), start: start, end: end))
        }
    }
}
