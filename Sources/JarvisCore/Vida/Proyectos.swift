import Foundation

// MARK: - Proyectos que Jarvis aprende hablando
//
// «Tengo un proyecto que se llama Fingest, estos son los links: https://…» → Jarvis lo guarda (si dices que sí) y
// después «voy a trabajar en Fingest» abre esos enlaces. Aquí vive solo la lógica pura (sin archivos ni pantallas).
//
// proyectos.json (en openjarvis-local, fuera de git, permiso 600):
//   { "proyectos": [ { "nombre": "Fingest", "alias": [], "enlaces": ["https://github.com/…"] } ] }

public struct Proyecto: Codable, Equatable, Sendable {
    public var nombre: String
    public var alias: [String]
    public var enlaces: [String]

    public init(nombre: String, alias: [String] = [], enlaces: [String] = []) {
        self.nombre = nombre
        self.alias = alias
        self.enlaces = enlaces
    }
}

/// Lo que Jarvis entendió que le estás enseñando; no se guarda hasta que digas «sí».
public struct ProjectDraft: Equatable, Sendable {
    public var name: String
    public var urls: [String]
    public init(name: String, urls: [String]) {
        self.name = name
        self.urls = urls
    }
}

public struct ProjectBook: Codable, Equatable, Sendable {
    public var proyectos: [Proyecto]

    public init(proyectos: [Proyecto] = []) { self.proyectos = proyectos }

    public static let maxProjects = 50
    public static let maxLinks = 12

    public enum Learned: Equatable, Sendable {
        case created
        case updated(added: Int)
        case unchanged
        case full
    }

    // MARK: Leer y escribir

    public static func decode(_ data: Data) -> ProjectBook? { try? JSONDecoder().decode(ProjectBook.self, from: data) }

    public func encoded() -> Data? {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try? enc.encode(self)
    }

    // MARK: Validación (nada de lo que se diga decide otra cosa que un enlace https o un nombre sencillo)

    public static func isValidURL(_ s: String) -> Bool {
        guard s.count <= 500, !s.contains(where: { $0.isWhitespace }),
              let u = URL(string: s), u.scheme == "https", u.user == nil, u.password == nil,
              let host = u.host, host.contains("."), !host.hasPrefix("."), !host.hasSuffix(".") else { return false }
        return true
    }

    public static func isValidName(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespaces)
        guard (2...40).contains(t.count) else { return false }
        return t.range(of: #"^[\p{L}\p{N}][\p{L}\p{N} ._-]*$"#, options: .regularExpression) != nil
    }

    // MARK: Encontrar un proyecto en lo que dices

    static func words(_ s: String) -> [String] {
        Intent.fold(s).lowercased()
            .split(whereSeparator: { !($0.isLetter || $0.isNumber) })
            .map(String.init)
    }

    /// «Fin Gest» y «fingest» son lo mismo: se compara sin espacios, tildes ni mayúsculas.
    static func key(_ s: String) -> String { words(s).joined() }

    private func keys(of p: Proyecto) -> [String] {
        ([p.nombre] + p.alias).map(Self.key).filter { $0.count >= 3 }
    }

    /// El proyecto del que hablas, aunque el dictado lo escriba un poco distinto («finguest», «fin gest»).
    public func find(in text: String) -> Proyecto? {
        let w = Self.words(text)
        guard !w.isEmpty, !proyectos.isEmpty else { return nil }
        var best: (project: Proyecto, dist: Int)?
        for n in 1...3 where w.count >= n {
            for start in 0...(w.count - n) {
                let candidate = w[start..<(start + n)].joined()
                for p in proyectos {
                    for k in keys(of: p) {
                        let d: Int
                        if candidate == k { d = 0 }
                        else if k.count >= 5, candidate.count >= 4 {
                            let tolerance = k.count >= 10 ? 2 : 1
                            let dist = Wake.distance(Array(candidate), Array(k))
                            guard dist <= tolerance else { continue }
                            d = dist
                        } else { continue }
                        if best == nil || d < best!.dist { best = (p, d) }
                    }
                }
            }
        }
        return best?.project
    }

    /// El proyecto que se llama EXACTAMENTE así (sin parecidos): para saber si ya existe.
    func exact(_ name: String) -> Int? {
        let k = Self.key(name)
        return proyectos.firstIndex(where: { keys(of: $0).contains(k) })
    }

    // MARK: Aprender

    /// Los enlaces de este borrador que todavía no están guardados (sin repetir).
    public func newLinks(in draft: ProjectDraft) -> [String] {
        let have = exact(draft.name).map { Set(proyectos[$0].enlaces) } ?? []
        var seen = Set<String>()
        return draft.urls.filter { Self.isValidURL($0) && !have.contains($0) && seen.insert($0).inserted }
    }

    /// Guarda el borrador: crea el proyecto o le suma enlaces nuevos (sin repetir ni pasar del máximo).
    public mutating func learn(_ draft: ProjectDraft) -> Learned {
        let name = draft.name.trimmingCharacters(in: .whitespaces)
        guard Self.isValidName(name) else { return .unchanged }
        let fresh = newLinks(in: ProjectDraft(name: name, urls: draft.urls))
        guard !fresh.isEmpty else { return .unchanged }

        if let i = exact(name) {
            let room = max(0, Self.maxLinks - proyectos[i].enlaces.count)
            let add = Array(fresh.prefix(room))
            guard !add.isEmpty else { return .full }
            proyectos[i].enlaces += add
            return .updated(added: add.count)
        }
        guard proyectos.count < Self.maxProjects else { return .full }
        // «Investigación disciplinar» también se llama «investigación» (la primera palabra, si es larga).
        var alias: [String] = []
        let parts = name.split(separator: " ").map(String.init)
        if parts.count >= 2, Self.key(parts[0]).count >= 5 { alias.append(parts[0]) }
        proyectos.append(Proyecto(nombre: name, alias: alias, enlaces: Array(fresh.prefix(Self.maxLinks))))
        return .created
    }
}

// MARK: - Entender la frase

public enum ProjectTalk {
    // MARK: Enlaces

    /// Los enlaces https que aparecen en el texto (sin signos pegados al final, sin repetir).
    public static func urls(in text: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: #"https?://[^\s<>"'\)\]]+"#) else { return [] }
        let ns = text as NSString
        var out: [String] = []
        for m in re.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            var u = ns.substring(with: m.range)
            while let last = u.last, ".,;:!?»”".contains(last) { u.removeLast() }
            if ProjectBook.isValidURL(u), !out.contains(u) { out.append(u) }
        }
        return out
    }

    // MARK: Enseñar un proyecto

    private static let nameKeywords: Set<String> = ["proyecto", "proyectos", "materia", "asignatura"]
    private static let leadFillers: Set<String> = [
        "nuevo", "nueva", "que", "se", "llama", "llamado", "llamada", "llamara", "de", "del", "la", "el", "es",
        "un", "una", "mi", "este", "esta", "y",
    ]
    private static let nameStops: Set<String> = [
        "abre", "abrir", "abreme", "tiene", "tienen", "estos", "estas", "esos", "esas", "son", "quiero", "cuando",
        "siempre", "con", "los", "las", "donde", "para", "en", "aqui", "aca", "ahi", "te", "y", "es", "que", "mi",
        "nuevo", "nueva", "link", "links", "enlace", "enlaces", "documento", "documentos", "ese", "esa", "este", "esta",
    ]
    private static let teachCues: Set<String> = [
        "link", "links", "enlace", "enlaces", "documento", "documentos", "agrega", "agregale", "guarda", "guardalo",
        "anade", "anadele", "suma", "sumale",
    ]

    private static func punctuationTrimmed(_ s: String) -> String {
        s.trimmingCharacters(in: CharacterSet(charactersIn: " ,.:;¡!¿?\"'()«»“”"))
    }

    /// Hasta 3 palabras que forman un nombre; se corta en una palabra de parada, un enlace o un signo de puntuación.
    private static func takeName(_ tokens: [String], from start: Int) -> String? {
        var j = start
        var name: [String] = []
        while j < tokens.count, name.count < 3 {
            let raw = tokens[j]
            let clean = punctuationTrimmed(raw)
            if clean.isEmpty || raw.lowercased().hasPrefix("http") || nameStops.contains(ProjectBook.key(clean)) { break }
            name.append(clean)
            if let last = raw.last, ",.:;!?".contains(last) { break }
            j += 1
        }
        let joined = name.joined(separator: " ")
        return ProjectBook.isValidName(joined) ? joined : nil
    }

    /// El nombre que dijiste después de «proyecto» o «materia»: «un proyecto que se llama Fingest.» → «Fingest».
    public static func declaredName(_ text: String) -> String? {
        let tokens = text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard let i = tokens.firstIndex(where: { nameKeywords.contains(ProjectBook.key(punctuationTrimmed($0))) }) else { return nil }
        var j = i + 1
        // «proyecto de la universidad llamado Fingest»: si dice «llamado/se llama», el nombre viene después.
        let ahead = tokens[min(j, tokens.count)..<min(tokens.count, j + 6)]
        if let k = ahead.firstIndex(where: { ["llama", "llamado", "llamada"].contains(ProjectBook.key($0)) }) { j = k + 1 }
        while j < tokens.count, leadFillers.contains(ProjectBook.key(punctuationTrimmed(tokens[j]))) { j += 1 }
        return takeName(tokens, from: j)
    }

    /// ¿Me estás enseñando un proyecto? Hace falta un enlace y: o decir «proyecto/materia X», o nombrar uno que ya conozco
    /// junto a «link», «documento», «agrega»… (así «anota revisar este link» no se confunde con enseñar).
    public static func teach(_ text: String, book: ProjectBook) -> ProjectDraft? {
        let links = urls(in: text)
        guard !links.isEmpty else { return nil }
        // Lo que va DENTRO de un enlace («…/fingest-front») no cuenta como nombrar el proyecto.
        let spoken = text.replacingOccurrences(of: #"https?://\S+"#, with: " ", options: .regularExpression)
        if let known = book.find(in: spoken), ProjectBook.words(spoken).contains(where: teachCues.contains) {
            return ProjectDraft(name: known.nombre, urls: links)
        }
        if let name = declaredName(text) { return ProjectDraft(name: name, urls: links) }
        return nil
    }

    // MARK: Trabajar en un proyecto

    private static let workCues = [
        " trabajar en ", " trabajando en ", " trabajo en ", " abre ", " abrir ", " abreme ", " ejecuta ", " ejecutar ",
        " empecemos ", " empezar ", " comencemos ", " vamos con ", " voy con ", " inicia ", " iniciar ", " arranca ",
        " lanza ", " estudiar ", " hacer ", " haciendo ", " avanzar ", " avanzando ", " seguir con ", " continuar ",
    ]

    /// ¿Dices que vas a trabajar o abrir algo? (junto a un proyecto que conozco, abre sus enlaces).
    public static func wantsToWork(_ text: String) -> Bool {
        let t = " " + ProjectBook.words(text).joined(separator: " ") + " "
        return workCues.contains(where: { t.contains($0) })
    }

    private static let workStarts = ["voy a trabajar en", "vamos a trabajar en", "quiero trabajar en", "necesito trabajar en",
                                     "estoy trabajando en", "ahora trabajo en"]
    private static let notAProject: Set<String> = [
        "mi", "mis", "la", "el", "los", "las", "un", "una", "unos", "unas", "esto", "eso", "esta", "este", "casa", "clase",
        "universidad", "uni", "gym", "gimnasio", "trabajo", "tarea", "tareas", "algo", "lo", "otra", "otro", "todo",
    ]

    /// «Voy a trabajar en Zaza» (un nombre que no conozco): Jarvis puede ofrecerte enseñárselo.
    /// No salta con «voy a trabajar en mi tarea de inglés» ni «en el gym».
    public static func unknownWorkName(_ text: String) -> String? {
        let tokens = text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        let folded = tokens.map { ProjectBook.key($0) }
        for start in workStarts {
            let parts = start.split(separator: " ").map { ProjectBook.key(String($0)) }
            guard folded.count > parts.count else { continue }
            for at in 0...(folded.count - parts.count - 1) where Array(folded[at..<(at + parts.count)]) == parts {
                let j = at + parts.count
                guard !notAProject.contains(folded[j]) else { return nil }
                return takeName(tokens, from: j)
            }
        }
        return nil
    }

    // MARK: Lo que Jarvis dice

    static func links(_ n: Int) -> String { n == 1 ? "1 enlace" : "\(n) enlaces" }

    /// «¿Lo guardo?» con los datos reales que entendió.
    public static func confirmQuestion(_ d: ProjectDraft, book: ProjectBook) -> String {
        let fresh = book.newLinks(in: d).count
        if book.exact(d.name) != nil {
            return "Ya conozco «\(d.name)», señor. ¿Le agrego \(links(fresh)) nuevo\(fresh == 1 ? "" : "s")? Dígame sí o no."
        }
        return "Entendido, señor. ¿Guardo el proyecto «\(d.name)» con \(links(fresh))? Dígame sí o no."
    }

    public static func nothingNew(_ name: String) -> String { "Ya tengo esos enlaces en «\(name)», señor." }

    public static func saved(_ d: ProjectDraft, result: ProjectBook.Learned) -> String {
        switch result {
        case .created: return "Guardado, señor. Cuando me diga «voy a trabajar en \(d.name)», abro sus enlaces."
        case .updated(let n): return "Listo, señor. Le agregué \(links(n)) a «\(d.name)»."
        case .unchanged: return nothingNew(d.name)
        case .full: return "No puedo guardar más, señor: llegué al límite de proyectos o de enlaces."
        }
    }

    public static func opened(_ p: Proyecto, count: Int) -> String {
        count == 0 ? "«\(p.nombre)» todavía no tiene enlaces guardados, señor. Envíeme sus links y se los guardo."
                   : "Enseguida, señor. Abro «\(p.nombre)»: \(links(count))."
    }

    public static func unknown(_ name: String) -> String {
        "No conozco «\(name)», señor. Si es un proyecto, escríbame: «tengo un proyecto que se llama \(name)» y pegue sus links."
    }
}
