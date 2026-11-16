import Foundation

/// De qué te cuenta Jarvis las novedades: solo IA o gym (Diego lo pidió así).
public enum NewsKind: String, Equatable, Sendable, CaseIterable {
    case ai, gym

    public var title: String { self == .ai ? "IA" : "gimnasio" }
    /// «las novedades de IA» / «las novedades del gym»
    public var phrase: String { self == .ai ? "de IA" : "del gym" }
}

/// Un titular de una página pública.
public struct Headline: Equatable, Sendable {
    public let title: String
    public let link: String
    public let date: Date?
    public let source: String
    public init(title: String, link: String, date: Date?, source: String) {
        self.title = title; self.link = link; self.date = date; self.source = source
    }
}

/// Novedades de IA y de gym, de páginas públicas en español. Todo es código: se leen los TITULARES tal cual, sin pedirle
/// al modelo que los resuma (un modelo pequeño se inventaría cosas). Lo único que sale a internet es pedir esas páginas:
/// nunca viaja nada tuyo.
public enum News {
    public struct Feed: Equatable, Sendable {
        public let url: String
        public let source: String
        /// Si algún enlace contiene esto, se prefiere (en Vitónica, «entrenamiento»).
        public let prefer: String?
    }

    /// La lista cerrada de páginas que Jarvis puede leer.
    public static func feeds(_ kind: NewsKind) -> [Feed] {
        switch kind {
        case .ai:
            return [Feed(url: "https://www.xataka.com/tag/inteligencia-artificial/rss2.xml", source: "Xataka", prefer: "robotica-e-ia"),
                    Feed(url: "https://www.genbeta.com/tag/inteligencia-artificial/rss2.xml", source: "Genbeta", prefer: nil)]
        case .gym:
            return [Feed(url: "https://www.vitonica.com/index.xml", source: "Vitónica", prefer: "entrenamiento"),
                    Feed(url: "https://www.mundoentrenamiento.com/feed/", source: "Mundo Entrenamiento", prefer: nil)]
        }
    }

    // MARK: Entender lo que dices

    // «ella», «eia» y «i a» son cómo se oye o se escribe «IA» al dictar.
    private static let aiWords: Set<String> = ["ia", "ai", "ella", "eia", "aia", "inteligencia", "artificial", "chatgpt", "claude", "gpt"]
    private static let gymWords: Set<String> = ["gym", "gimnasio", "gimnasia", "ejercicio", "ejercicios", "fitness", "entrenamiento", "entrenar", "deporte", "deportes", "pesas"]

    /// «IA», «inteligencia artificial», «el gym»… Si dices las dos o ninguna, no se adivina.
    public static func choice(_ text: String) -> NewsKind? {
        let list = MorningRoutine.words(text)
        let w = Set(list)
        let spelled = zip(list, list.dropFirst()).contains { $0 == "i" && $1 == "a" }      // «i a»
        let ai = !w.isDisjoint(with: aiWords) || spelled, gym = !w.isDisjoint(with: gymWords)
        if ai && !gym { return .ai }
        if gym && !ai { return .gym }
        return nil
    }

    /// «Novedades de IA», «qué hay de nuevo en el gym», «noticias de inteligencia artificial».
    public static func request(_ text: String) -> NewsKind? {
        let t = " " + MorningRoutine.words(text).joined(separator: " ") + " "
        let asks = ["novedades", "novedad", "noticias", "noticia", "que hay de nuevo", "algo nuevo", "lo ultimo", "lo mas nuevo", "actualidad"]
        guard asks.contains(where: { t.contains(" \($0) ") }) else { return nil }
        return choice(text)
    }

    /// «Dime una noticia del día», «dame las novedades»: piden novedades pero no dicen de qué. Se les pregunta.
    public static func needsKind(_ text: String) -> Bool {
        let t = " " + MorningRoutine.words(text).joined(separator: " ") + " "
        let topic = ["noticia", "noticias", "novedades"]
        let asking = ["dime", "dame", "cuentame", "quiero", "quisiera", "hay", "cuales", "cual", "alguna", "algun", "tienes", "cuenta"]
        return topic.contains { t.contains(" \($0) ") } && asking.contains { t.contains(" \($0) ") } && choice(text) == nil
    }

    // MARK: Lo que dice Jarvis

    public static let question = "Señor, ¿quiere que le diga las novedades de IA o del gym?"
    public static let whichOne = "¿Las novedades de IA o del gym, señor?"
    public static let retry = "Perdone, no le entendí. ¿Las novedades de IA, del gym, o ninguna?"
    public static func unavailable(_ kind: NewsKind) -> String {
        "No pude traer las novedades \(kind.phrase), señor. Quizá no hay internet o la página no respondió."
    }

    // MARK: Leer las páginas

    /// Lee los titulares de un RSS o Atom. Lo que no se entiende se ignora.
    public static func parse(_ data: Data, source: String) -> [Headline] {
        let p = FeedParser(source: source)
        let xml = XMLParser(data: data)
        xml.delegate = p
        xml.shouldProcessNamespaces = false
        xml.parse()
        return p.items
    }

    /// Los más recientes (hasta 3 por defecto), de los últimos 7 días, sin repetir. Con `prefer`, los de esa sección primero.
    public static func pick(_ all: [(feed: Feed, headlines: [Headline])], now: Date, max: Int = 3, maxAgeDays: Int = 7) -> [Headline] {
        let limit = now.addingTimeInterval(-Double(maxAgeDays) * 86_400)
        var seen = Set<String>()
        var fresh: [(h: Headline, preferred: Bool)] = []
        for (feed, items) in all {
            for h in items {
                guard let d = h.date, d >= limit, d <= now.addingTimeInterval(3_600) else { continue }
                let key = MorningRoutine.words(h.title).prefix(8).joined(separator: " ")
                guard !key.isEmpty, seen.insert(key).inserted else { continue }
                fresh.append((h, feed.prefer.map { h.link.contains($0) } ?? false))
            }
        }
        // Primero los preferidos (más recientes antes), luego el resto.
        let sorted = fresh.sorted { a, b in
            if a.preferred != b.preferred { return a.preferred }
            return (a.h.date ?? .distantPast) > (b.h.date ?? .distantPast)
        }
        return Array(sorted.prefix(max).map { $0.h })
    }

    /// Un titular listo para decirlo en voz alta: sin comillas raras ni remates larguísimos.
    public static func clean(_ title: String, maxLength: Int = 150) -> String {
        var s = title.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        while s.contains("  ") { s = s.replacingOccurrences(of: "  ", with: " ") }
        if s.count > maxLength {
            let cut = s.prefix(maxLength)
            if let space = cut.lastIndex(of: " ") { s = String(cut[..<space]) } else { s = String(cut) }
            s = s.trimmingCharacters(in: CharacterSet(charactersIn: " ,;:-–—")) + "…"
        }
        return s
    }

    /// Lo que se dice en voz alta y se escribe en el chat.
    public static func spoken(_ kind: NewsKind, _ picks: [Headline]) -> String {
        guard !picks.isEmpty else { return unavailable(kind) }
        let order = ["Primero", "Segundo", "Tercero", "Cuarto", "Quinto"]
        let lines = picks.enumerated().map { i, h -> String in
            let t = clean(h.title)
            let closed = t.hasSuffix(".") || t.hasSuffix("…") || t.hasSuffix("?") || t.hasSuffix("!")
            return "\(order[min(i, order.count - 1)]): \(t)\(closed ? "" : ".")"
        }
        let intro = picks.count == 1 ? "Esta es la novedad \(kind.phrase), señor." : "Estas son las novedades \(kind.phrase), señor."
        return ([intro] + lines).joined(separator: " ")
    }

    /// Lo mismo para el chat, una línea por titular y con la fuente.
    public static func chatText(_ kind: NewsKind, _ picks: [Headline]) -> String {
        guard !picks.isEmpty else { return unavailable(kind) }
        let rows = picks.map { "• \(clean($0.title)) (\($0.source))" }
        return "Novedades \(kind.phrase), señor:\n" + rows.joined(separator: "\n")
    }
}

/// Lector de RSS y Atom (solo título, enlace y fecha).
private final class FeedParser: NSObject, XMLParserDelegate {
    let source: String
    var items: [Headline] = []
    private var inItem = false
    private var text = ""
    private var title = "", link = "", dateText = ""

    init(source: String) { self.source = source }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
        if name == "item" || name == "entry" { inItem = true; title = ""; link = ""; dateText = "" }
        // Atom: <link href="…"/>
        if inItem, name == "link", let href = attributes["href"], link.isEmpty { link = href }
        text = ""
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }
    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) { text += String(decoding: CDATABlock, as: UTF8.self) }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if inItem {
            switch name {
            case "title": if title.isEmpty { title = value }
            case "link": if link.isEmpty { link = value }
            case "pubDate", "published", "updated", "dc:date": if dateText.isEmpty { dateText = value }
            case "item", "entry":
                inItem = false
                if !title.isEmpty { items.append(Headline(title: title, link: link, date: Self.date(dateText), source: source)) }
            default: break
            }
        }
        text = ""
    }

    static func date(_ s: String) -> Date? {
        guard !s.isEmpty else { return nil }
        let rfc = DateFormatter()
        rfc.locale = Locale(identifier: "en_US_POSIX")
        for f in ["EEE, dd MMM yyyy HH:mm:ss Z", "EEE, dd MMM yyyy HH:mm:ss zzz", "dd MMM yyyy HH:mm:ss Z"] {
            rfc.dateFormat = f
            if let d = rfc.date(from: s) { return d }
        }
        let iso = ISO8601DateFormatter()
        if let d = iso.date(from: s) { return d }
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return iso.date(from: s)
    }
}
