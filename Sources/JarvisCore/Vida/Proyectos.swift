import Foundation

// MARK: - Proyectos que Jarvis aprende hablando
//
// «Tengo un proyecto que se llama Fingest, mi front está en /Users/…/front, mi back en /Users/…/back, el local es
// http://localhost:5173» → Jarvis lo entiende, te lo cuenta y lo guarda si dices que sí. Después «voy a trabajar en
// Fingest» abre: los enlaces (navegador), una pestaña de Warp por terminal (con `claude` o `npm run dev`), los archivos
// (PDF…) y, cuando el servidor responde, la dirección local. Aquí vive solo la lógica pura (sin abrir nada de verdad).
//
// proyectos.json (en openjarvis-local, fuera de git, permiso 600):
//   { "proyectos": [ { "nombre": "Fingest", "alias": [], "enlaces": ["https://…"],
//       "terminales": [ { "nombre": "front", "carpeta": "/Users/…/front", "comandos": ["claude"] } ],
//       "archivos": ["/Users/…/guia.pdf"], "local": "http://localhost:5173/" } ] }
// Los campos nuevos son opcionales: un proyecto guardado solo con enlaces sigue funcionando.

/// Una pestaña de terminal: una carpeta y los comandos que corren ahí (solo los de la lista cerrada).
public struct Terminal: Codable, Equatable, Sendable {
    public var nombre: String
    public var carpeta: String
    public var comandos: [String]

    public init(nombre: String, carpeta: String, comandos: [String] = []) {
        self.nombre = nombre
        self.carpeta = carpeta
        self.comandos = comandos
    }
}

public struct Proyecto: Codable, Equatable, Sendable {
    public var nombre: String
    public var alias: [String]
    public var enlaces: [String]
    public var terminales: [Terminal]
    public var archivos: [String]
    public var local: String?
    /// «Protocolo de inicio»: al empezar a trabajar, Claude Code en cada carpeta, sincronizar con GitHub, levantar los servidores
    /// en orden y abrir la página (ver `ProjectProtocol`). Solo lo activas tú al enseñar el proyecto.
    public var protocolo: Bool?

    public init(nombre: String, alias: [String] = [], enlaces: [String] = [], terminales: [Terminal] = [],
                archivos: [String] = [], local: String? = nil, protocolo: Bool? = nil) {
        self.nombre = nombre
        self.alias = alias
        self.enlaces = enlaces
        self.terminales = terminales
        self.archivos = archivos
        self.local = local
        self.protocolo = protocolo
    }

    enum CodingKeys: String, CodingKey { case nombre, alias, enlaces, terminales, archivos, local, protocolo }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        nombre = try c.decode(String.self, forKey: .nombre)
        alias = try c.decodeIfPresent([String].self, forKey: .alias) ?? []
        enlaces = try c.decodeIfPresent([String].self, forKey: .enlaces) ?? []
        terminales = try c.decodeIfPresent([Terminal].self, forKey: .terminales) ?? []
        archivos = try c.decodeIfPresent([String].self, forKey: .archivos) ?? []
        local = try c.decodeIfPresent(String.self, forKey: .local)
        protocolo = try c.decodeIfPresent(Bool.self, forKey: .protocolo)
    }

    /// ¿Tiene algo que abrir?
    public var isEmpty: Bool { enlaces.isEmpty && terminales.isEmpty && archivos.isEmpty && local == nil }
}

/// Qué hay en una ruta del computador (lo averigua la app; el Core solo lo pregunta, así se puede probar sin disco).
public enum PathKind: Equatable, Sendable {
    /// Una carpeta; `hasDevScript` si tiene `package.json` con el script «dev».
    case folder(hasDevScript: Bool)
    /// Un archivo que Jarvis puede abrir con su app (PDF, documento…).
    case file
    /// No existe, está fuera de tu carpeta personal o no es algo que se deba abrir.
    case missing
}

public typealias PathInspector = @Sendable (String) -> PathKind

/// Una ruta que dijiste, con la palabra que la acompañaba («mi front: /Users/…» → label «front»).
public struct PathRef: Equatable, Sendable {
    public var label: String
    public var path: String
    public init(label: String, path: String) {
        self.label = label
        self.path = path
    }
}

/// Lo que Jarvis entendió que le estás enseñando; no se guarda hasta que digas «sí».
public struct ProjectDraft: Equatable, Sendable {
    public var name: String
    public var urls: [String]
    public var terminales: [Terminal]
    public var archivos: [String]
    public var local: String?
    /// Rutas que dijiste pero no encontró: no se guardan y se te avisa.
    public var notFound: [String]
    /// El texto que pegaste pide un protocolo de inicio (sincronizar con GitHub y levantar todo en orden).
    public var protocolo: Bool

    public init(name: String, urls: [String] = [], terminales: [Terminal] = [], archivos: [String] = [],
                local: String? = nil, notFound: [String] = [], protocolo: Bool = false) {
        self.name = name
        self.urls = urls
        self.terminales = terminales
        self.archivos = archivos
        self.local = local
        self.notFound = notFound
        self.protocolo = protocolo
    }
}

public struct ProjectBook: Codable, Equatable, Sendable {
    public var proyectos: [Proyecto]

    public init(proyectos: [Proyecto] = []) { self.proyectos = proyectos }

    public static let maxProjects = 50
    public static let maxLinks = 12
    public static let maxTerminals = 8
    public static let maxFiles = 8

    /// Lista CERRADA de comandos que una terminal de un proyecto puede correr. Nada de lo que se diga se ejecuta.
    public static let allowedCommands: [String] = ["claude", "npm run dev", "npm start", "pnpm dev", "yarn dev", "bun dev"]

    public enum Learned: Equatable, Sendable {
        case created
        case updated(added: Int)
        case unchanged
        case full
    }

    /// Lo que un borrador traería de NUEVO (sin repetir lo que ya está guardado).
    public struct Additions: Equatable, Sendable {
        public var links: [String]
        public var terminales: [Terminal]
        public var archivos: [String]
        public var local: String?
        public var protocolo = false
        /// Terminales que ya existían SIN comandos y ahora traen (p. ej. el backend que ahora abre Claude): se actualizan, no se duplican.
        public var upgrades: [Terminal] = []
        public var count: Int { links.count + terminales.count + archivos.count + (local == nil ? 0 : 1) + (protocolo ? 1 : 0) + upgrades.count }
        public var isEmpty: Bool { count == 0 }
    }

    // MARK: Leer y escribir

    public static func decode(_ data: Data) -> ProjectBook? { try? JSONDecoder().decode(ProjectBook.self, from: data) }

    public func encoded() -> Data? {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try? enc.encode(self)
    }

    // MARK: Validación (nada de lo que se diga decide otra cosa que un enlace https, una ruta sencilla o un comando de la lista)

    public static func isValidURL(_ s: String) -> Bool {
        guard s.count <= 500, !s.contains(where: { $0.isWhitespace }),
              let u = URL(string: s), u.scheme == "https", u.user == nil, u.password == nil,
              let host = u.host, host.contains("."), !host.hasPrefix("."), !host.hasSuffix(".") else { return false }
        return true
    }

    /// La dirección del servidor de tu computador («http://localhost:5173/»): solo localhost o 127.0.0.1.
    public static func isValidLocal(_ s: String) -> Bool {
        guard s.count <= 200, !s.contains(where: { $0.isWhitespace }),
              let u = URL(string: s), let scheme = u.scheme, ["http", "https"].contains(scheme),
              u.user == nil, u.password == nil, let host = u.host, host == "localhost" || host == "127.0.0.1" else { return false }
        if let port = u.port { return (1...65535).contains(port) }
        return true
    }

    /// Una ruta absoluta sencilla: sin «..», comillas, barras invertidas ni caracteres de control.
    public static func isValidPath(_ s: String) -> Bool {
        guard s.hasPrefix("/"), (2...400).contains(s.count), !s.contains("..") else { return false }
        return !s.unicodeScalars.contains { $0.value < 32 || $0.value == 127 || $0 == "\"" || $0 == "\\" }
    }

    public static func isValidName(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespaces)
        guard (2...40).contains(t.count) else { return false }
        return t.range(of: #"^[\p{L}\p{N}][\p{L}\p{N} ._-]*$"#, options: .regularExpression) != nil
    }

    public static func isValidTerminal(_ t: Terminal) -> Bool {
        isValidName(t.nombre) && isValidPath(t.carpeta) && t.comandos.count <= 3
            && t.comandos.allSatisfy { allowedCommands.contains($0) }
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

    private static func sameTerminal(_ a: Terminal, _ b: Terminal) -> Bool { a.carpeta == b.carpeta && a.comandos == b.comandos }

    /// Lo que este borrador traería de nuevo para su proyecto (sin repetir ni guardar nada inválido).
    public func additions(for draft: ProjectDraft) -> Additions {
        let existing = exact(draft.name).map { proyectos[$0] }
        let haveLinks = Set(existing?.enlaces ?? [])
        var seenLinks = Set<String>()
        let links = draft.urls.filter { Self.isValidURL($0) && !haveLinks.contains($0) && seenLinks.insert($0).inserted }

        var terminales: [Terminal] = []
        var upgrades: [Terminal] = []
        for t in draft.terminales where Self.isValidTerminal(t) {
            let have = existing?.terminales ?? []
            if have.contains(where: { Self.sameTerminal($0, t) }) || terminales.contains(where: { Self.sameTerminal($0, t) }) || upgrades.contains(where: { Self.sameTerminal($0, t) }) { continue }
            // La misma carpeta y nombre, antes sin comandos: se completa en vez de duplicar la terminal.
            if !t.comandos.isEmpty, have.contains(where: { $0.carpeta == t.carpeta && $0.nombre == t.nombre && $0.comandos.isEmpty }) {
                upgrades.append(t)
            } else {
                terminales.append(t)
            }
        }

        let haveFiles = Set(existing?.archivos ?? [])
        var seenFiles = Set<String>()
        let archivos = draft.archivos.filter { Self.isValidPath($0) && !haveFiles.contains($0) && seenFiles.insert($0).inserted }

        var local: String?
        if let l = draft.local, Self.isValidLocal(l), l != existing?.local { local = l }
        return Additions(links: links, terminales: terminales, archivos: archivos, local: local,
                         protocolo: draft.protocolo && existing?.protocolo != true, upgrades: upgrades)
    }

    /// Guarda el borrador: crea el proyecto o le suma lo nuevo (sin repetir ni pasar de los máximos). Nunca borra.
    public mutating func learn(_ draft: ProjectDraft) -> Learned {
        let name = draft.name.trimmingCharacters(in: .whitespaces)
        guard Self.isValidName(name) else { return .unchanged }
        var d = draft
        d.name = name
        let add = additions(for: d)
        guard !add.isEmpty else { return .unchanged }

        if let i = exact(name) {
            var p = proyectos[i]
            let l = Array(add.links.prefix(max(0, Self.maxLinks - p.enlaces.count)))
            let t = Array(add.terminales.prefix(max(0, Self.maxTerminals - p.terminales.count)))
            let f = Array(add.archivos.prefix(max(0, Self.maxFiles - p.archivos.count)))
            let added = l.count + t.count + f.count + (add.local == nil ? 0 : 1) + (add.protocolo ? 1 : 0) + add.upgrades.count
            guard added > 0 else { return .full }
            p.enlaces += l
            p.terminales += t
            p.archivos += f
            if let loc = add.local { p.local = loc }
            if add.protocolo { p.protocolo = true }
            for u in add.upgrades {
                if let k = p.terminales.firstIndex(where: { $0.carpeta == u.carpeta && $0.nombre == u.nombre && $0.comandos.isEmpty }) { p.terminales[k].comandos = u.comandos }
            }
            proyectos[i] = p
            return .updated(added: added)
        }
        guard proyectos.count < Self.maxProjects else { return .full }
        // «Investigación disciplinar» también se llama «investigación» (la primera palabra, si es larga).
        var alias: [String] = []
        let parts = name.split(separator: " ").map(String.init)
        if parts.count >= 2, Self.key(parts[0]).count >= 5 { alias.append(parts[0]) }
        proyectos.append(Proyecto(nombre: name, alias: alias, enlaces: Array(add.links.prefix(Self.maxLinks)),
                                  terminales: Array(add.terminales.prefix(Self.maxTerminals)),
                                  archivos: Array(add.archivos.prefix(Self.maxFiles)), local: add.local,
                                  protocolo: add.protocolo ? true : nil))
        return .created
    }
}

// MARK: - Entender la frase

public enum ProjectTalk {
    // MARK: Enlaces, direcciones locales y rutas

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

    /// La dirección local del servidor que dijiste («http://localhost:5173/»), si la hay.
    public static func localURL(in text: String) -> String? {
        // Con http(s):// el puerto es opcional; sin él hace falta el puerto («localhost:5173»), para no confundir la palabra «localhost».
        let patterns = [#"https?://(?:localhost|127\.0\.0\.1)(?::[0-9]{1,5})?(?:/[^\s<>"'\)\]]*)?"#,
                        #"(?<![\w/])(?:localhost|127\.0\.0\.1):[0-9]{1,5}(?:/[^\s<>"'\)\]]*)?"#]
        for pattern in patterns {
            guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
                  let m = re.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)) else { continue }
            var u = (text as NSString).substring(with: m.range)
            while let last = u.last, ".,;:!?»”".contains(last) { u.removeLast() }
            if !u.lowercased().hasPrefix("http") { u = "http://" + u }
            let fixed = u.replacingOccurrences(of: "LOCALHOST", with: "localhost", options: .caseInsensitive)
            if ProjectBook.isValidLocal(fixed) { return fixed }
        }
        return nil
    }

    private static let pathPattern = #"(?<![\w/.:])(?:/Users/[^/\s]+|~)/[^\n]*"#

    /// Las rutas del computador que dijiste: una por línea, hasta el final de la línea (así valen los espacios del nombre).
    /// La palabra que la precede («mi front: /Users/…») da la etiqueta: front, back o el nombre de la carpeta.
    public static func pathRefs(in text: String) -> [PathRef] {
        var out: [PathRef] = []
        for line in text.components(separatedBy: .newlines) {
            guard let r = line.range(of: pathPattern, options: .regularExpression) else { continue }
            var path = String(line[r]).trimmingCharacters(in: .whitespaces)
            while let last = path.last, ",;".contains(last) { path.removeLast() }
            guard ProjectBook.isValidPath(path), !out.contains(where: { $0.path == path }) else { continue }
            let before = ProjectBook.words(String(line[..<r.lowerBound]))
            let base = path.split(separator: "/").last.map(String.init) ?? "carpeta"
            let label: String
            if before.contains(where: { $0.hasPrefix("front") }) { label = "front" }
            else if before.contains(where: { $0.hasPrefix("back") }) { label = "back" }
            else if ProjectBook.key(base).hasPrefix("front") { label = "front" }
            else { label = String(base.filter { $0.isLetter || $0.isNumber || " ._-".contains($0) }.prefix(30)) }
            out.append(PathRef(label: label.isEmpty ? "carpeta" : label, path: path))
        }
        return out
    }

    /// ¿Hay varias rutas en una MISMA línea? Pasa cuando al copiar y pegar se pierden los saltos de línea: como una ruta va
    /// «hasta el final de la línea», quedarían todas fundidas en una sola, rota. Jarvis pide que las mandes una por línea.
    public static func hasGluedPaths(_ text: String) -> Bool {
        guard let start = try? NSRegularExpression(pattern: #"(?<![\w/.:])(?:/Users/[^/\s]+|~)/"#) else { return false }
        for line in text.components(separatedBy: .newlines) {
            let all = NSRange(line.startIndex..., in: line)
            if start.numberOfMatches(in: line, range: all) >= 2 { return true }
        }
        return false
    }

    /// Lo que dijiste con la voz, SIN enlaces ni rutas (lo que va dentro de «…/fingest-front» no cuenta como nombrar el proyecto).
    static func spokenPart(_ text: String) -> String {
        var s = text.replacingOccurrences(of: #"https?://\S+"#, with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: pathPattern, with: " ", options: .regularExpression)
        return s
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
        "archivo", "archivos", "carpeta", "carpetas", "todo", "toda", "esto", "eso", "lo",
        // Palabras de «dónde está», nunca el nombre: «Proyecto Fingest, ruta: /Users/…» es «Fingest», no «Fingest Ruta».
        "ruta", "rutas", "direccion", "localhost", "local", "front", "back", "pdf", "terminal", "terminales", "nombre", "proyecto", "proyectos",
    ]
    private static let teachCues: Set<String> = [
        "link", "links", "enlace", "enlaces", "documento", "documentos", "agrega", "agregale", "guarda", "guardalo",
        "anade", "anadele", "suma", "sumale", "carpeta", "carpetas", "archivo", "archivos", "front", "back", "pdf",
        "local", "localhost", "ruta", "rutas", "terminal", "terminales",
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

    /// «fingest» → «Fingest» (si lo escribiste todo en minúscula); lo que ya tiene mayúsculas se deja igual.
    static func titled(_ s: String) -> String {
        guard s == s.lowercased(), let first = s.first else { return s }
        return first.uppercased() + s.dropFirst()
    }

    /// El nombre que dijiste después de «proyecto» o «materia»: «un proyecto que se llama Fingest.» → «Fingest».
    public static func declaredName(_ text: String) -> String? {
        // Cada renglón por separado: «Proyecto Fingest⏎Ruta: /Users/…» no mezcla el nombre con lo del renglón siguiente.
        for line in text.split(whereSeparator: { $0.isNewline }) {
            if let name = declaredNameInLine(String(line)) { return name }
        }
        return nil
    }

    /// «guarda esto como Fingest», «llámalo Fingest», «ponle de nombre Fingest», «el nombre es Fingest»: el nombre lo dices tú, tal cual.
    /// Tiene prioridad sobre cualquier palabra «proyecto» que aparezca dentro de un texto pegado.
    public static func explicitName(_ text: String) -> String? {
        let text = text.replacingOccurrences(of: "*", with: "").replacingOccurrences(of: "`", with: "")
        let pattern = #"(?i)(?:gu[aá]rd(?:a|alo|ala|ar)\s+(?:esto\s+|eso\s+|todo\s+)?como|ll[aá]ma(?:lo|la)|ponle\s+(?:de\s+)?nombre|el\s+nombre\s+(?:del\s+proyecto\s+)?es)\s+["«“']?([^\n.,;:!?"»”']{2,40})"#
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let r = Range(m.range(at: 1), in: text) else { return nil }
        let name = text[r].trimmingCharacters(in: .whitespaces)
        let first = ProjectBook.key(String(name.split(separator: " ").first ?? ""))
        guard ProjectBook.isValidName(name), !nameStops.contains(first), !notAProject.contains(first) else { return nil }
        return titled(name)
    }

    /// «Protocolo automático de inicio… sincronizar con GitHub…»: el texto pegado trae un procedimiento de arranque.
    public static func mentionsProtocol(_ text: String) -> Bool {
        let w = Set(ProjectBook.words(text))
        return w.contains("protocolo") && !w.isDisjoint(with: ["sincronizar", "sincronizacion", "github", "servidores", "servidor"])
    }

    /// El título del texto pegado: «# **FINGEST — CONFIGURACIÓN, RECURSOS…**» → «Fingest». Solo la primera línea con contenido,
    /// si es un título (empieza con #), y lo que va antes de «—», «–», « - » o «:».
    public static func headingName(_ text: String) -> String? {
        guard let first = text.split(whereSeparator: { $0.isNewline }).map({ $0.trimmingCharacters(in: .whitespaces) }).first(where: { !$0.isEmpty }),
              first.hasPrefix("#") else { return nil }
        var line = first.replacingOccurrences(of: "*", with: "").replacingOccurrences(of: "`", with: "")
        line = String(line.drop(while: { $0 == "#" || $0 == " " }))
        for sep in ["—", "–", " - ", ":"] { if let r = line.range(of: sep) { line = String(line[..<r.lowerBound]) } }
        let name = line.trimmingCharacters(in: CharacterSet(charactersIn: " .,;"))
        let words = name.split(separator: " ")
        guard (1...3).contains(words.count), ProjectBook.isValidName(name) else { return nil }
        let first0 = ProjectBook.key(String(words[0]))
        guard !nameStops.contains(first0), !notAProject.contains(first0), !teachCues.contains(first0) else { return nil }
        // «FINGEST» (un título en mayúsculas) → «Fingest»; lo que ya mezcla mayúsculas y minúsculas se deja igual.
        return name == name.uppercased() ? words.map { $0.prefix(1).uppercased() + $0.dropFirst().lowercased() }.joined(separator: " ") : titled(name)
    }

    /// Una línea que es el nombre de un archivo («FORMATO GUIA DEL PROYECTO … .pdf») no declara el nombre del proyecto.
    private static func looksLikeFileName(_ line: String) -> Bool {
        line.range(of: #"\.(pdf|docx?|xlsx?|pptx?|png|jpe?g|txt|md|zip)\b"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static func declaredNameInLine(_ text: String) -> String? {
        if looksLikeFileName(text) { return nil }
        let tokens = text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard let i = tokens.firstIndex(where: { nameKeywords.contains(ProjectBook.key(punctuationTrimmed($0))) }) else { return nil }
        var j = i + 1
        // «proyecto de la universidad llamado Fingest»: si dice «llamado/se llama», el nombre viene después.
        let ahead = tokens[min(j, tokens.count)..<min(tokens.count, j + 6)]
        if let k = ahead.firstIndex(where: { ["llama", "llamado", "llamada"].contains(ProjectBook.key($0)) }) { j = k + 1 }
        while j < tokens.count, leadFillers.contains(ProjectBook.key(punctuationTrimmed(tokens[j]))) { j += 1 }
        return takeName(tokens, from: j)
    }

    /// «Guarda esto como Fingest», «guárdalo»: lo pediste explícito, así que se guarda sin volver a preguntar.
    public static func explicitSave(_ text: String) -> Bool {
        let w = Set(ProjectBook.words(spokenPart(text)))
        return !w.isDisjoint(with: ["guarda", "guardalo", "guardala", "guardar", "guardame", "registra", "registralo", "memoriza", "memorizalo", "agregalo", "anadelo"])
    }

    /// Pegó rutas o una dirección local y habló de «el proyecto», pero no hay nombre que entender (y no es de uno que ya conozca).
    public static func givesDataWithoutName(_ text: String) -> Bool {
        let text = text.replacingOccurrences(of: "*", with: "").replacingOccurrences(of: "`", with: "")
        guard !pathRefs(in: text).isEmpty || localURL(in: text) != nil else { return false }
        let spoken = spokenPart(text)
        return explicitName(spoken) == nil && headingName(spoken) == nil && declaredName(spoken) == nil
            && ProjectBook.words(spoken).contains { nameKeywords.contains($0) }
    }

    public static let askName = "No entendí cómo se llama el proyecto, señor. Dígame, por ejemplo: «mi proyecto se llama Fingest» y pegue otra vez las rutas."

    /// Las terminales que salen de una carpeta: en el «front» se abre Claude Code y, si tiene script «dev», su servidor;
    /// en las demás carpetas, solo el servidor (o la carpeta sola si no tiene).
    static func terminals(label: String, path: String, hasDev: Bool) -> [Terminal] {
        let isFront = label.lowercased().hasPrefix("front")
        var out: [Terminal] = []
        if isFront { out.append(Terminal(nombre: label, carpeta: path, comandos: ["claude"])) }
        if hasDev { out.append(Terminal(nombre: "\(label) servidor", carpeta: path, comandos: ["npm run dev"])) }
        else if !isFront { out.append(Terminal(nombre: label, carpeta: path)) }
        return out
    }

    /// ¿Me estás enseñando un proyecto? Hace falta algo que guardar (un enlace https, una carpeta o archivo, o una dirección
    /// local) y: o decir «proyecto/materia X», o nombrar uno que ya conozco junto a «link», «carpeta», «archivo»…
    /// (así «anota revisar este link» no se confunde con enseñar). `inspect` dice qué hay en cada ruta.
    public static func teach(_ text: String, book: ProjectBook, lastProject: String? = nil, inspect: PathInspector = { _ in .missing }) -> ProjectDraft? {
        // Si pegas texto con formato (negritas **así** o `código`), se quita: «**Fingest**» debe leerse «Fingest».
        let text = text.replacingOccurrences(of: "*", with: "").replacingOccurrences(of: "`", with: "")
        let links = urls(in: text)
        let local = localURL(in: text)
        let refs = pathRefs(in: text)
        guard !links.isEmpty || local != nil || !refs.isEmpty else { return nil }

        // Lo que va DENTRO de un enlace o una ruta («…/fingest-front») no cuenta como nombrar el proyecto.
        let spoken = spokenPart(text)
        let name: String
        if let said = explicitName(spoken) {
            name = said
        } else if let known = book.find(in: spoken), ProjectBook.words(spoken).contains(where: teachCues.contains) {
            name = known.nombre
        } else if let declared = declaredName(spoken) {
            name = titled(declared)
        } else if let heading = headingName(spoken) {
            name = heading
        } else if let last = lastProject, book.proyectos.contains(where: { $0.nombre == last }),
                  local != nil, links.isEmpty, refs.isEmpty, ProjectBook.words(spoken).count <= 6 {
            // Pegaste solo una dirección local («http://localhost:5173/login»): es la del proyecto en el que vas.
            name = last
        } else {
            return nil
        }

        var terminales: [Terminal] = []
        var archivos: [String] = []
        var notFound: [String] = []
        for ref in refs {
            switch inspect(ref.path) {
            case .folder(let hasDev): terminales += terminals(label: ref.label, path: ref.path, hasDev: hasDev)
            case .file: archivos.append(ref.path)
            case .missing: notFound.append(ref.path)
            }
        }
        let protocolo = mentionsProtocol(spoken)
        // Con protocolo, el backend también abre Claude Code (una instancia por carpeta; antes solo el front la tenía).
        if protocolo { terminales = terminales.map { $0.comandos.isEmpty ? Terminal(nombre: $0.nombre, carpeta: $0.carpeta, comandos: ["claude"]) : $0 } }
        return ProjectDraft(name: name, urls: links, terminales: terminales, archivos: archivos, local: local, notFound: notFound,
                            protocolo: protocolo)
    }

    // MARK: Trabajar en un proyecto

    private static let workCues = [
        " trabajar en ", " trabajando en ", " trabajo en ", " abre ", " abrir ", " abreme ", " ejecuta ", " ejecutar ",
        " empecemos ", " empezar ", " comencemos ", " vamos con ", " voy con ", " inicia ", " iniciar ", " arranca ",
        " lanza ", " estudiar ", " hacer ", " haciendo ", " avanzar ", " avanzando ", " seguir con ", " continuar ",
        " trabajemos ", " trabajamos ", " trabaja ", " trabajen ", " a trabajar ", " avancemos ", " sigamos ", " continuemos ",
        " retomemos ", " retomar ", " estudiemos ", " repasemos ",
        " empieza ", " empiezo ", " empiece ", " empiezas ", " comienza ", " comienzo ", " comience ",
        " abra ", " abras ", " abran ", " levante ", " levantalo ", " levantala ", " ejecute ", " ejecutes ", " inicie ", " arranque ",
        " lance ", " prenda ",
    ]

    /// ¿Dices que vas a trabajar o abrir algo? (junto a un proyecto que conozco, abre todo lo suyo).
    /// «¿Por qué cuando te digo que trabajemos Fingest no abres eso?»: no es una pregunta de curiosidad, es una queja; se hace lo pedido.
    public static func complainsNotOpening(_ text: String) -> Bool {
        let t = " " + ProjectBook.words(text).joined(separator: " ") + " "
        return [" no abres ", " no abre ", " no abriste ", " no lo abres ", " no lo abre ", " no los abres ", " no corres ", " no levantas ",
                " no despliegas ", " no lo corres ", " no lo levantas ", " no haces eso ", " no lo haces "].contains(where: { t.contains($0) })
    }
    /// ¿La queja es por no correr / levantar / desplegar (y no por no abrir)?
    public static func complainsNotRunning(_ text: String) -> Bool {
        let t = " " + ProjectBook.words(text).joined(separator: " ") + " "
        return [" no corres ", " no levantas ", " no despliegas ", " no lo corres ", " no lo levantas "].contains(where: { t.contains($0) })
    }

    /// «Empecemos / trabajemos / vamos con…»: una orden de ponerse a trabajar (no solo de correr un servidor).
    public static func startsWork(_ text: String) -> Bool {
        let t = " " + ProjectBook.words(text).joined(separator: " ") + " "
        return [" empecemos ", " empezar ", " comencemos ", " trabajar ", " trabajemos ", " trabajamos ", " vamos con ", " voy con "].contains(where: { t.contains($0) })
    }

    public static func wantsToWork(_ text: String) -> Bool {
        let t = " " + ProjectBook.words(text).joined(separator: " ") + " "
        return workCues.contains(where: { t.contains($0) })
    }

    private static let workStarts = ["empieza con el proyecto de", "empieza con el proyecto", "empieza con mi proyecto de", "empieza con mi proyecto",
                                     "empieza con", "empiezo con", "voy a empezar con", "vamos a empezar con", "empecemos con",
                                     "comienza con", "comencemos con", "trabajemos con", "voy a trabajar en", "vamos a trabajar en", "quiero trabajar en", "necesito trabajar en",
                                     "estoy trabajando en", "ahora trabajo en",
                                     "ejecuta el proyecto", "ejecuta mi proyecto", "abre el proyecto", "abre mi proyecto",
                                     "inicia el proyecto", "inicia mi proyecto", "arranca el proyecto", "arranca mi proyecto"]
    private static let notAProject: Set<String> = [
        "mi", "mis", "la", "el", "los", "las", "un", "una", "unos", "unas", "esto", "eso", "esta", "este", "casa", "clase",
        "universidad", "uni", "gym", "gimnasio", "trabajo", "tarea", "tareas", "algo", "lo", "otra", "otro", "todo",
    ]

    /// «Voy a trabajar en Zaza» (un nombre que no conozco): Jarvis puede ofrecerte enseñárselo.
    /// No salta con «voy a trabajar en mi tarea de inglés» ni «en el gym».
    // MARK: «Corre / despliega el proyecto»: levantar los servidores en Warp (sin Claude)

    private static let runStrong = [" corre ", " correr ", " corra ", " despliega ", " desplegar ", " levanta ", " levantar ",
                                    " prende ", " prender ", " enciende ", " encender ", " deploy ", " run ",
                                    " despliegue ", " despliegues ", " corras ", " levantes ", " levante ", " prendas ", " enciendas ",
                                    " levantalo ", " levantala ", " levantalos ", " correlo ", " correla ", " despliegalo ", " despliegala ",
                                    " levantarlo ", " correrlo ", " desplegarlo "]
    private static let runWeak = [" ejecuta ", " ejecutar ", " inicia ", " iniciar ", " arranca ", " arrancar ", " lanza ", " lanzar ",
                                  " pon ", " poner ", " activa ", " activar ", " ejecutes ", " inicies ", " arranques ", " lances "]
    private static let runTargets = [" proyecto ", " servidor ", " servidores ", " server ", " front ", " frontend ", " back ", " backend ",
                                     " api ", " app ", " aplicacion ", " pagina ", " sitio ", " localhost ", " dev "]
    /// «Corre las pruebas» no es levantar el proyecto: eso es de Claude o de otra orden.
    private static let runExcluded = [" prueba ", " pruebas ", " test ", " tests ", " testeo ", " testing ", " lint ", " build ", " compilar ",
                                       " compila ", " migracion ", " migraciones ", " script ", " scripts ", " consulta ", " universidad "]

    /// «Corre el proyecto», «despliega Fingest», «levanta el servidor», «arranca el back»: levantar lo que el proyecto necesita en Warp.
    /// `projectNamed`: la frase nombra un proyecto que Jarvis conoce. «Despliegue» aquí es siempre LOCAL: Jarvis nunca publica en internet.
    public static func wantsToRun(_ text: String, projectNamed: Bool) -> Bool {
        let t = " " + ProjectBook.words(text).joined(separator: " ") + " "
        if runExcluded.contains(where: { t.contains($0) }) { return false }
        let hasTarget = runTargets.contains(where: { t.contains($0) })
        if runStrong.contains(where: { t.contains($0) }) { return hasTarget || projectNamed }
        if runWeak.contains(where: { t.contains($0) }) { return hasTarget && !t.contains(" proyecto ") }   // «ejecuta el proyecto» sigue abriéndolo todo
        return false
    }

    /// El comando que levanta una carpeta, según los scripts de su `package.json` y su gestor (por los archivos «lock»).
    /// Solo devuelve comandos de la lista cerrada `allowedCommands`. nil si no tiene script «dev» ni «start».
    public static func serverCommand(scripts: Set<String>, lockfiles: Set<String>) -> String? {
        if scripts.contains("dev") {
            if lockfiles.contains("pnpm-lock.yaml") { return "pnpm dev" }
            if lockfiles.contains("yarn.lock") { return "yarn dev" }
            if lockfiles.contains("bun.lockb") || lockfiles.contains("bun.lock") { return "bun dev" }
            return "npm run dev"
        }
        return scripts.contains("start") ? "npm start" : nil
    }

    /// Lo que Jarvis dice después de levantar los servidores. `started`: (nombre de la terminal, comando).
    public static func running(_ p: Proyecto, started: [(name: String, command: String)], waitingLocal: String?) -> String {
        guard !started.isEmpty else {
            return "No encontré cómo correr «\(p.nombre)», señor: ninguna de sus carpetas tiene un script «dev» ni «start». Dígame qué comando usa y se lo enseño."
        }
        let parts = started.map { "\($0.name) con \($0.command)" }
        let list = parts.count > 1 ? parts.dropLast().joined(separator: ", ") + " y " + parts.last! : parts[0]
        let wait = waitingLocal.map { " En cuanto responda, abro \(display($0))." } ?? ""
        return "Enseguida, señor. Levanto «\(p.nombre)» en Warp: \(list).\(wait)"
    }

    public static func noProjectToRun(known: [String]) -> String {
        known.isEmpty
            ? "No tengo ningún proyecto guardado para correr, señor. Enséñeme uno: «tengo un proyecto que se llama X, mi front: /Users/…»."
            : "¿Cuál proyecto, señor? Conozco: \(known.joined(separator: ", ")). Dígame, por ejemplo: «corre \(known[0])»."
    }

    /// La página local más probable de un servidor de desarrollo, mirando el texto de su script «dev»
    /// («vite» → 5173, «next» → 3000, «ng serve» → 4200…). Un puerto escrito en el script manda. nil si no se puede saber.
    public static func guessLocal(devScript: String) -> String? {
        let s = devScript.lowercased()
        if let re = try? NSRegularExpression(pattern: #"(?:--port|-p)[ =]([0-9]{2,5})"#),
           let m = re.firstMatch(in: s, range: NSRange(location: 0, length: (s as NSString).length)),
           let r = Range(m.range(at: 1), in: s), let port = Int(s[r]), (1...65535).contains(port) {
            return "http://localhost:\(port)/"
        }
        for (key, port) in [("vite", 5173), ("next", 3000), ("react-scripts", 3000), ("nuxt", 3000), ("ng serve", 4200), ("astro", 4321),
                            ("webpack", 8080), ("vue-cli-service", 8080)] where s.contains(key) {
            return "http://localhost:\(port)/"
        }
        return nil
    }

    /// Palabras de una respuesta corta de verdad («sí», «no gracias», «sí, ponla»). Si trae otra palabra («no abriste esto»),
    /// NO es un sí/no: es otra cosa y sigue su camino.
    private static let answerWords: Set<String> = [
        "si", "no", "claro", "dale", "adelante", "vamos", "comencemos", "ok", "okay", "esa", "esta", "sugerida", "perfecto", "nada", "luego",
        "gracias", "por", "favor", "ponla", "ponlo", "pon", "hazlo", "haz", "eso", "senor", "jarvis", "ya", "mejor", "ahora", "despues", "quiero",
        "que", "bien", "vale", "listo", "correcto", "supuesto", "seguro", "obvio", "nop", "nope", "sip", "aja", "hagale", "haga", "autorizo",
        "autoriza", "la", "lo", "playlist", "musica", "novedades", "ia", "gym", "de", "del", "las", "los", "cuentame", "dime", "pues",
    ]
    public static func isPlainAnswer(_ text: String) -> Bool {
        guard !text.contains("?"), !text.contains("¿") else { return false }
        let w = ProjectBook.words(text)
        return !w.isEmpty && w.count <= 4 && w.allSatisfy { answerWords.contains($0) }
    }

    /// ¿Habla de la página local («abre el localhost»)? Sirve para avisar si no la tengo guardada.
    public static func mentionsLocal(_ text: String) -> Bool {
        let t = " " + ProjectBook.words(text).joined(separator: " ") + " "
        return [" localhost ", " local ", " la pagina ", " el sitio ", " el login "].contains(where: { t.contains($0) })
    }

    public static func localMissing(_ p: Proyecto) -> String {
        "Todavía no tengo la dirección local de «\(p.nombre)», señor. Pásemela, por ejemplo «http://localhost:5173», y la guardo."
    }

    public static let terminalsAlreadyOpen = "Sus terminales ya estaban abiertas desde hace un momento: no las dupliqué."

    public static func localGuessed(_ guess: String) -> String {
        "No tenía su dirección local guardada: probé con \(display(guess)). Si es otra, pásemela y la guardo."
    }

    public static func unknownWorkName(_ text: String) -> String? {
        let tokens = text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        let folded = tokens.map { ProjectBook.key($0) }
        for start in workStarts {
            let parts = start.split(separator: " ").map { ProjectBook.key(String($0)) }
            guard folded.count > parts.count else { continue }
            for at in 0...(folded.count - parts.count - 1) where Array(folded[at..<(at + parts.count)]) == parts {
                let j = at + parts.count
                guard !notAProject.contains(folded[j]) else { return nil }
                return takeName(tokens, from: j).map(titled)
            }
        }
        return nil
    }

    // MARK: «¿Qué proyectos tienes?»: lo contesta el código con lo que hay guardado (el modelo no sabe y se inventaba uno)

    private static let askProjectsCues = [
        " que proyectos ", " cuales proyectos ", " cuantos proyectos ", " proyectos tienes ", " proyectos tengo ", " proyectos conoces ",
        " proyectos hay ", " tienes algun proyecto ", " tienes proyectos ", " tienes un proyecto ", " conoces algun proyecto ",
        " conoces el proyecto ", " conoces un proyecto ", " tienes el proyecto ", " proyecto en tu memoria ", " proyectos en tu memoria ",
        " proyectos guardados ", " proyectos en memoria ", " proyecto guardado ", " sabes de algun proyecto ",
    ]

    public static func asksAboutProjects(_ text: String) -> Bool {
        let t = " " + ProjectBook.words(text).joined(separator: " ") + " "
        return askProjectsCues.contains(where: { t.contains($0) })
    }

    /// La respuesta, con los nombres que hay guardados. Si preguntas por uno («¿tienes un proyecto llamado Fingest?»), dice si lo tiene.
    public static func projectsInfo(_ text: String, book: ProjectBook) -> String {
        let names = book.proyectos.map(\.nombre)
        let list = names.count > 1 ? names.dropLast().joined(separator: ", ") + " y " + names.last! : (names.first ?? "")
        if names.isEmpty {
            return "No tengo ningún proyecto guardado, señor. Enséñeme uno: «mi proyecto se llama Fingest» y pegue sus rutas, una por línea."
        }
        if let known = book.find(in: text) { return "Sí, señor: tengo «\(known.nombre)». Guardados: \(list)." }
        let named = !Set(ProjectBook.words(text)).isDisjoint(with: ["llamado", "llamada", "llama", "llame"])
        let asked = named ? declaredName(text.replacingOccurrences(of: " llamado ", with: " proyecto llamado ", options: .caseInsensitive)) : nil
        if let asked { return "No tengo «\(asked)», señor. Tengo guardado\(names.count > 1 ? "s" : ""): \(list)." }
        return "Tengo guardado\(names.count > 1 ? "s" : ""): \(list)."
    }

    // MARK: A qué Claude se lo dices (y dónde)

    /// «… en segundo plano»: el encargo corre sin abrir nada (Jarvis te cuenta al final). Si no lo dices, se abre Claude Code en Warp a la vista.
    public static func wantsBackground(_ text: String) -> Bool {
        hasPhrase(text, ["en segundo plano", "en background", "sin abrir warp", "sin abrir nada", "por detras", "sin que lo vea", "en silencio"])
    }

    /// «Tanto en el front como en el back», «en los dos», «ambos».
    public static func mentionsBoth(_ text: String) -> Bool {
        let w = Set(ProjectBook.words(text))
        let front = !w.isDisjoint(with: ["front", "frontend", "cliente"]), back = !w.isDisjoint(with: ["back", "backend", "servidor"])
        return (front && back) || !w.isDisjoint(with: ["ambos", "ambas"]) || hasPhrase(text, ["los dos", "las dos", "los 2", "front y back", "tanto en front"])
    }

    /// Las carpetas del proyecto que nombraste: «el front», «el backend», o su nombre aunque el dictado lo destroce («Soft Tour_Fingest» →
    /// `softure_fingest`). Una terminal por carpeta distinta; vacío si no nombraste ninguna.
    public static func mentionedTerminals(_ text: String, in p: Proyecto) -> [Terminal] {
        let w = ProjectBook.words(text)
        let set = Set(w)
        var out: [Terminal] = []
        func add(_ t: Terminal) { if !out.contains(where: { $0.carpeta == t.carpeta }) { out.append(t) } }
        let wantsFront = !set.isDisjoint(with: ["front", "frontend", "cliente"]), wantsBack = !set.isDisjoint(with: ["back", "backend", "servidor"])
        for t in p.terminales {
            let isFront = ProjectProtocol.role(of: t) == "Frontend"
            if (isFront && wantsFront) || (!isFront && wantsBack) { add(t); continue }
            let name = ProjectBook.key((t.carpeta as NSString).lastPathComponent)
            guard name.count >= 5 else { continue }
            for n in 1...3 where w.count >= n {
                for start in 0...(w.count - n) {
                    let cand = w[start..<(start + n)].joined()
                    let tol = name.count >= 12 ? 3 : (name.count >= 8 ? 2 : 1)
                    if cand == name || (cand.count >= 4 && Wake.distance(Array(cand), Array(name)) <= tol) { add(t) }
                }
            }
        }
        return out
    }

    // MARK: «Muéstrame lo que hace Claude»

    /// «Muéstrame lo que hace Claude», «quiero ver a Claude», «abre el registro de Claude», «¿qué le dices a Claude?».
    public static func asksToSeeClaude(_ text: String) -> Bool {
        let t = " " + ProjectBook.words(text).joined(separator: " ") + " "
        guard t.contains(" claude ") else { return false }
        return [" muestrame ", " ensename ", " quiero ver ", " dejame ver ", " ver lo que ", " ver a claude ", " abre el registro ", " abreme el registro ", " abre la ventana de claude ",
                " que le dices ", " que le dijiste ", " que te responde ", " que te dice claude ", " que te contesta ", " que le pides ", " que le pediste ",
                " transcripcion de claude ", " registro de claude ", " lo que hace claude ", " lo que le dices a claude ", " lo que le dijiste a claude "].contains(where: { t.contains($0) })
    }

    // MARK: «Haz git pull»: sincronizar con GitHub

    /// «Git pull», «sincroniza con GitHub», «trae los cambios de GitHub», «actualiza los repositorios». No es «git push».
    public static func wantsSync(_ text: String) -> Bool {
        let t = " " + ProjectBook.words(text).joined(separator: " ") + " "
        if t.contains(" git push ") || t.contains(" no hagas ") { return false }
        if [" git pull ", " git fetch ", " hacer pull ", " haz pull ", " hagas pull ", " un pull ", " el pull "].contains(where: { t.contains($0) }) { return true }
        let sync = [" sincroniza ", " sincronizar ", " sincronices ", " sincronizame ", " actualiza ", " actualizar ", " actualices ", " trae ", " traer ", " baja ", " descarga ", " descargar "]
        let what = [" repositorios ", " repositorio ", " repos ", " github ", " los cambios de github ", " cambios nuevos "]
        return sync.contains(where: { t.contains($0) }) && what.contains(where: { t.contains($0) })
    }

    /// «Solo en el front» / «en el backend» / «en los dos»: nil = todos los repositorios del proyecto.
    public static func syncScope(_ text: String) -> String? {
        let w = Set(ProjectBook.words(text))
        let front = !w.isDisjoint(with: ["front", "frontend", "cliente"])
        let back = !w.isDisjoint(with: ["back", "backend", "servidor"])
        if front && !back { return "Frontend" }
        if back && !front { return "Backend" }
        return nil
    }

    // MARK: «Dile a Claude que…»

    /// Una orden para Claude Code: lo que Jarvis le escribe y el proyecto (si lo nombraste).
    public struct ClaudeOrder: Equatable, Sendable {
        public let project: Proyecto?
        public let instruction: String
    }

    private static let claudeCues: Set<String> = ["dile", "digas", "diga", "dices", "pidele", "escribele", "mandale",
                                                  "ordenale", "indicale", "hazle", "pasale", "avisale"]
    private static let claudeFillers: Set<String> = ["y", "le", "les", "lo", "dile", "digas", "diga", "dices", "dice", "di",
                                                     "pidele", "escribele", "mandale", "ordenale", "indicale", "que", "para",
                                                     "entonces", "a"]
    /// Palabras de relleno que no cuentan como «contexto» antes de nombrar a Claude.
    private static let claudeNoise: Set<String> = ["si", "pero", "jarvis", "necesito", "quiero", "por", "favor", "ok", "okay",
                                                   "oye", "abre", "abras", "abrir"]
    public static let maxPrompt = 1500

    /// «Dile a Claude que haga un testeo del módulo CDT» → la instrucción para Claude Code. Solo con una orden clara
    /// («dile…», «necesito que Claude revise…») y sin signo de pregunta. Si antes de nombrar a Claude dijiste bastante
    /// contexto («necesito hacer un testeo al módulo CDT en Fingest, abre Claude Code y dile que verifique…»), se le pasa
    /// tu mensaje completo para que no pierda ese contexto.
    public static func claudeOrder(_ text: String, book: ProjectBook) -> ClaudeOrder? {
        let plain = text.replacingOccurrences(of: "*", with: "").replacingOccurrences(of: "`", with: "")
        guard !plain.contains("?"), !plain.contains("¿") else { return nil }
        let w = ProjectBook.words(plain)
        let cue = w.contains(where: claudeCues.contains) || (" " + w.joined(separator: " ") + " ").contains(" que claude ")
        guard cue else { return nil }
        let tokens = plain.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        func key(_ s: String) -> String { ProjectBook.key(punctuationTrimmed(s)) }
        guard let i = tokens.firstIndex(where: { key($0) == "claude" }) else { return nil }
        var j = i + 1
        if j < tokens.count, key(tokens[j]) == "code" { j += 1 }
        while j < tokens.count, claudeFillers.contains(key(tokens[j])) { j += 1 }
        guard tokens.count - j >= 2 else { return nil }
        let instruction = tokens[j...].joined(separator: " ")
        let context = tokens[..<i].filter { t in
            let k = key(t)
            return !claudeFillers.contains(k) && !claudeCues.contains(k) && !claudeNoise.contains(k)
        }
        let message = context.count >= 4 ? tokens.joined(separator: " ") : instruction
        guard let clean = cleanPrompt(message) else { return nil }
        return ClaudeOrder(project: book.find(in: plain), instruction: clean)
    }

    /// El texto que se le escribe a Claude Code: sin saltos ni caracteres de control, sin «-» al inicio (no se confunde con
    /// una opción) y de largo limitado.
    public static func cleanPrompt(_ s: String) -> String? {
        let spaced = s.unicodeScalars.map { ($0.value < 32 || $0.value == 127) ? " " : String($0) }.joined()
        var t = spaced.split(whereSeparator: { $0 == " " }).joined(separator: " ")
        t = String(t.drop(while: { $0 == "-" || $0 == " " }))
        if t.count > maxPrompt { t = String(t.prefix(maxPrompt)) }
        return t.count >= 3 ? t : nil
    }

    private static func hasPhrase(_ text: String, _ phrases: [String]) -> Bool {
        let t = " " + ProjectBook.words(text).joined(separator: " ") + " "
        return phrases.contains { t.contains(" \($0) ") }
    }

    /// «Cómo va Claude», «ya terminó Claude»: pregunta por el trabajo en marcha.
    public static func asksClaudeStatus(_ text: String) -> Bool {
        hasPhrase(text, ["como va claude", "como va claude code", "que hace claude", "que esta haciendo claude", "en que va claude",
                         "ya termino claude", "ya acabo claude", "claude ya termino", "claude ya acabo", "como le va a claude",
                         "como va con claude", "como va el trabajo de claude"])
    }

    /// «¿Cómo va?», «¿ya terminó?» (sin nombrar a Claude): solo vale mientras Claude está trabajando.
    public static func asksProgress(_ text: String) -> Bool {
        hasPhrase(text, ["como va", "como vamos", "como va el proyecto", "ya termino", "ya acabo", "ya esta", "en que va",
                         "cuanto falta", "que tal va", "como vas"])
    }

    /// «Sí, autorizo», «te autorizo», «permitido»: la autorización de verdad (no un simple «sí»).
    public static func grantsPermission(_ text: String) -> Bool {
        hasPhrase(text, ["si autorizo", "autorizo", "te autorizo", "autorizado", "tienes permiso", "te doy permiso", "permitido",
                         "si autoriza", "si lo autorizo", "autorizalo", "autoriza"])
    }

    /// «Cancela a Claude», «detén a Claude»: parar lo que esté haciendo.
    public static func wantsClaudeStopped(_ text: String) -> Bool {
        hasPhrase(text, ["cancela a claude", "cancela claude", "cancelar a claude", "deten a claude", "deten claude", "detener a claude",
                         "para a claude", "parar a claude", "frena a claude", "aborta a claude", "cancela a claude code",
                         "deten a claude code", "para a claude code"])
    }

    // MARK: Lo que Jarvis dice

    static func plural(_ n: Int, _ one: String, _ many: String) -> String { n == 1 ? "1 \(one)" : "\(n) \(many)" }
    static func links(_ n: Int) -> String { plural(n, "enlace", "enlaces") }

    /// «2 enlaces, 3 terminales (front, front servidor, back servidor), 1 archivo y la dirección localhost:5173».
    static func summary(_ a: ProjectBook.Additions) -> String {
        var parts: [String] = []
        if !a.links.isEmpty { parts.append(links(a.links.count)) }
        if !a.terminales.isEmpty {
            parts.append("\(plural(a.terminales.count, "terminal", "terminales")) (\(a.terminales.map(\.nombre).joined(separator: ", ")))")
        }
        if !a.archivos.isEmpty { parts.append(plural(a.archivos.count, "archivo", "archivos")) }
        if let l = a.local { parts.append("la dirección \(display(l))") }
        if !a.upgrades.isEmpty { parts.append("Claude Code en \(a.upgrades.map(\.nombre).joined(separator: ", "))") }
        if a.protocolo { parts.append("su protocolo de inicio (sincronizo con GitHub y levanto todo en orden)") }
        guard parts.count > 1 else { return parts.first ?? "nada" }
        return parts.dropLast().joined(separator: ", ") + " y " + parts.last!
    }

    /// «http://localhost:5173/» → «localhost:5173».
    static func display(_ local: String) -> String {
        guard let u = URL(string: local), let host = u.host else { return local }
        let base = u.port.map { "\(host):\($0)" } ?? host
        return (u.path.isEmpty || u.path == "/") ? base : base + u.path     // «localhost:5173/login»: la ruta también cuenta
    }

    /// «¿Lo guardo?» con los datos reales que entendió y lo que no encontró.
    public static func confirmQuestion(_ d: ProjectDraft, book: ProjectBook) -> String {
        let add = book.additions(for: d)
        let missing = d.notFound.isEmpty ? "" : " No encontré: \(d.notFound.joined(separator: "; "))."
        if book.exact(d.name) != nil {
            return "Ya conozco «\(d.name)», señor. ¿Le agrego \(summary(add))?\(missing) Dígame sí o no."
        }
        return "Entendido, señor. ¿Guardo el proyecto «\(d.name)» con \(summary(add))?\(missing) Dígame sí o no."
    }

    public static func nothingNew(_ d: ProjectDraft) -> String {
        d.notFound.isEmpty ? "Ya tengo todo eso en «\(d.name)», señor."
                           : "No pude usar nada de eso, señor. No encontré: \(d.notFound.joined(separator: "; "))."
    }

    public static func saved(_ d: ProjectDraft, result: ProjectBook.Learned) -> String {
        switch result {
        case .created: return "Guardado, señor. Cuando me diga «voy a trabajar en \(d.name)», abro todo lo de ese proyecto."
        case .updated(let n): return "Listo, señor. Le agregué \(plural(n, "cosa", "cosas")) a «\(d.name)»."
        case .unchanged: return nothingNew(d)
        case .full: return "No puedo guardar más, señor: llegué al límite de proyectos o de lo que cabe en uno."
        }
    }

    /// Lo que dice al abrir un proyecto: cuánto abrió de cada cosa y si espera al servidor.
    public static func opened(_ p: Proyecto, links: Int, terminals: Int, files: Int, waitingLocal: String?) -> String {
        var parts: [String] = []
        if links > 0 { parts.append(Self.links(links)) }
        if terminals > 0 { parts.append(plural(terminals, "terminal", "terminales")) }
        if files > 0 { parts.append(plural(files, "archivo", "archivos")) }
        guard !parts.isEmpty else {
            return p.isEmpty
                ? "«\(p.nombre)» todavía no tiene nada guardado, señor. Envíeme sus links, carpetas o archivos y se los guardo."
                : "No pude abrir nada de «\(p.nombre)», señor. Revise que las carpetas existan y que Warp y su navegador estén instalados."
        }
        let list = parts.count > 1 ? parts.dropLast().joined(separator: ", ") + " y " + parts.last! : parts[0]
        let wait = waitingLocal.map { " En cuanto el servidor responda, abro \(display($0))." } ?? ""
        return "Enseguida, señor. Abro «\(p.nombre)»: \(list).\(wait)"
    }

    // Lo que pregunta después de abrir el proyecto (como un mayordomo: primero la música, luego las novedades).
    public static let askPlaylist = "¿Quiere que ponga su playlist?"
    public static let askNews = "Mientras trabaja, ¿quiere que le cuente las novedades de IA?"
    public static let playlistOn = "Enseguida, señor. Reproduciendo su playlist."
    public static let playlistFailed = "No pude abrir su playlist, señor."

    /// El servidor ya respondió (y se abrió su dirección) o no respondió a tiempo.
    public static func serverReady(_ local: String, ok: Bool) -> String {
        ok ? "Su servidor ya responde, señor. Abrí \(display(local))."
           : "El servidor no respondió en 90 segundos, señor. Revise la terminal del proyecto."
    }

    public static func unknown(_ name: String) -> String {
        "No conozco «\(name)», señor. Si es un proyecto, escríbame: «tengo un proyecto que se llama \(name)» y pegue sus links, carpetas o archivos."
    }
}
