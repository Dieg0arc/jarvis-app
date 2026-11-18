import Foundation

// MARK: - Abrir apps y dar comandos, SIEMPRE con tu autorización
//
// «Abre Spotify» / «ejecuta el comando npm test en Fingest»: Jarvis entiende qué quieres, te dice EXACTAMENTE qué va a hacer
// («¿Abro «Spotify»?», «¿Corro `npm test` en la carpeta frontend_fingest?») y solo lo hace cuando contestas que sí. Sin tu sí
// no pasa nada. Lo que dices nunca se ejecuta directo: primero se muestra tal cual y esperas. Aquí vive solo lo puro (entender,
// vetar lo catastrófico, redactar); quien lo usa busca la app, corre el comando y cuenta el resultado.

/// Lo que espera tu «sí» o «no».
public enum PendingAction: Equatable, Sendable {
    case openApp(name: String, path: String)
    case runCommand(command: String, folder: String, inWarp: Bool)
    /// Un encargo nuevo para Claude en un proyecto con cambios sin guardar: lo haces tú responsable.
    case claudeDirty(project: String, instruction: String)
    /// Comandos exactos que a Claude se le negaron y que autorizas para que siga con lo que estaba haciendo.
    case claudeGrant(project: String, commands: [String])
}

public struct CommandRequest: Equatable, Sendable {
    public let command: String
    public let project: Proyecto?
    public let inWarp: Bool
}

public enum ActionTalk {
    // MARK: Abrir una app

    private static let appVerbs = "(?:abre|abrir|abreme|abrime|abrame|inicia|iniciar|lanza|lanzar|arranca|arrancar|enciende|encender|ejecuta|ejecutar)"
    /// Después de estos nombres NO es una app (es un proyecto, un archivo, una página…): sigue su camino normal.
    private static let notAnApp: Set<String> = [
        "proyecto", "proyectos", "carpeta", "archivo", "link", "enlace", "pagina", "sitio", "web", "url", "http", "https", "localhost",
        "esto", "eso", "todo", "algo", "mi", "mis", "tu", "tus", "otro", "otra", "uno", "una", "un", "el", "la", "los", "las",
        "universidad", "clase", "clases", "terminal", "terminales", "comando", "servidor", "servidores", "playlist", "musica", "claude",
    ]

    /// «Abre Spotify» → «Spotify». Solo verbos de abrir (con «ejecuta/inicia/lanza» hace falta decir «la app»); hasta 3 palabras.
    public static func appRequest(_ text: String) -> String? {
        let folded = Intent.fold(text).lowercased()
        let clean = String(folded.map { $0.isLetter || $0.isNumber || $0 == " " ? $0 : " " }).split(separator: " ").map(String.init)
        guard let v = clean.firstIndex(where: { $0.range(of: "^\(appVerbs)$", options: .regularExpression) != nil }) else { return nil }
        let generic = Set(["abre", "abrir", "abreme", "abrime", "abrame"]).contains(clean[v])
        var rest = Array(clean[(v + 1)...])
        let fillers: Set<String> = ["por", "favor", "jarvis", "ahora", "ya"]
        while let f = rest.first, fillers.contains(f) { rest.removeFirst() }
        var saidApp = false
        while let f = rest.first, ["la", "el", "una", "un", "mi", "app", "aplicacion", "programa", "de", "del"].contains(f) {
            if ["app", "aplicacion", "programa"].contains(f) { saidApp = true }
            rest.removeFirst()
        }
        guard generic || saidApp else { return nil }
        while let l = rest.last, fillers.contains(l) { rest.removeLast() }
        guard (1...3).contains(rest.count), !notAnApp.contains(rest[0]) else { return nil }
        // El nombre tal como se dijo, con la primera letra en mayúscula («spotify» → «Spotify»); la búsqueda no distingue mayúsculas.
        return rest.joined(separator: " ")
    }

    // MARK: Dar un comando

    private static let commandVerbs = "(?:ejecuta|ejecutar|ejecutame|corre|correr|correme|lanza|lanzar|escribe|escribir|escribeme|pon|ponle|mete|dale|manda|mandale|tipea)"

    /// «Ejecuta `npm test`», «corre el comando npm run dev en Fingest», «escribe en la terminal git status».
    /// Hace falta una marca clara (comillas inversas, «el comando…» o «en la terminal…»): «corre el proyecto» no es un comando.
    public static func commandRequest(_ text: String, book: ProjectBook = ProjectBook()) -> CommandRequest? {
        let original = text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        // 1) Entre comillas inversas.
        if let m = firstMatch(#"(?i)\b\#(commandVerbs)\b[^`]*`([^`]{1,300})`(.*)$"#, in: original) { return build(m[0], tail: m[1], book: book, original: original) }
        // 2) «el comando X» / «comando: X».
        if let m = firstMatch(#"(?i)\b\#(commandVerbs)\b[^\n]*?\bcomando\b\s*[:,]?\s*(?:es\s+)?(.+)$"#, in: original) {
            return build(m[0], tail: "", book: book, original: original)
        }
        // 3) «en la terminal / en Warp / en la consola X».
        if let m = firstMatch(#"(?i)\b\#(commandVerbs)\b[^\n]*?\b(?:en|a)\s+(?:la\s+|una\s+|el\s+)?(?:terminal|warp|consola)\b\s*[:,]?\s*(?:el\s+comando\s+)?(.+)$"#, in: original) {
            var r = build(m[0], tail: "", book: book, original: original)
            if r != nil { r = CommandRequest(command: r!.command, project: r!.project, inWarp: true) }
            return r
        }
        return nil
    }

    private static func firstMatch(_ pattern: String, in text: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (1..<m.numberOfRanges).map { i in Range(m.range(at: i), in: text).map { String(text[$0]) } ?? "" }
    }

    /// Arma la petición: quita «en Fingest» / «en Warp» del final, signos sueltos, y valida que parezca un comando.
    private static func build(_ raw: String, tail: String, book: ProjectBook, original: String) -> CommandRequest? {
        var cmd = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        var warp = false
        var project: Proyecto?
        // Lo que va después del comando («… en Fingest», «… en Warp»), cuando el comando va entre comillas inversas.
        let extra = Intent.fold(tail).lowercased()
        if !extra.isEmpty {
            if extra.contains("warp") || extra.contains("terminal") { warp = true }
            project = book.find(in: tail)
        } else {
            // Sin comillas: «npm run dev en Fingest» o «npm run dev en warp». Se corta el final si nombra un proyecto o Warp.
            let parts = cmd.split(separator: " ").map(String.init)
            for i in stride(from: parts.count - 1, through: 1, by: -1) where Intent.fold(parts[i]).lowercased() == "en" {
                let after = parts[(i + 1)...].joined(separator: " ")
                let f = Intent.fold(after).lowercased()
                if f == "warp" || f == "terminal" || f == "la terminal" || f == "una terminal" || f == "la consola" {
                    warp = true; cmd = parts[..<i].joined(separator: " "); break
                }
                if let p = book.find(in: after) { project = p; cmd = parts[..<i].joined(separator: " "); break }
            }
        }
        cmd = cmd.trimmingCharacters(in: CharacterSet(charactersIn: " .,;¡!¿?\"'«»“”"))
        guard isCommandLike(cmd) else { return nil }
        // Un dictado suele poner mayúscula a la primera letra («Npm run dev»): se corrige solo la primera palabra.
        if let first = cmd.split(separator: " ").first, first == first.prefix(1).uppercased() + first.dropFirst().lowercased(), !first.contains("/") {
            cmd = first.lowercased() + cmd.dropFirst(first.count)
        }
        let long = longRunning(cmd)
        return CommandRequest(command: cmd, project: project, inWarp: warp || long)
    }

    /// Parece un comando de verdad: una línea, no vacío, la primera palabra con letras, números o `./~-_`.
    public static func isCommandLike(_ s: String, maxLength: Int = 300) -> Bool {
        guard !s.isEmpty, s.count <= maxLength, !s.contains("\n"), !s.contains("\r") else { return false }
        guard let first = s.split(separator: " ").first else { return false }
        return first.range(of: #"^[A-Za-z0-9./~_@:+-]+$"#, options: .regularExpression) != nil
    }

    /// Servidores y vigilantes: no terminan solos, así que van a una pestaña de Warp en vez de esperar su resultado.
    public static func longRunning(_ cmd: String) -> Bool {
        let c = " " + Intent.fold(cmd).lowercased() + " "
        return ["npm run dev", "npm start", "npm run start", "npm run serve", "pnpm dev", "pnpm start", "yarn dev", "yarn start", "bun dev",
                "docker compose up", "docker-compose up", "vite", "next dev", "nodemon", "tail -f", "watch "].contains { c.contains(" \($0) ") || c.hasPrefix(" \($0)") }
    }

    // MARK: Lo catastrófico no se hace ni con tu sí

    /// Por qué Jarvis NO corre este comando aunque lo autorices (borrar todo, ser administrador, formatear, bajar y ejecutar a ciegas…).
    /// nil si se puede pedir. Es una red de seguridad contra un dictado mal entendido: lo demás sí se hace, con tu sí.
    public static func refusal(for cmd: String) -> String? {
        let c = " " + cmd.lowercased().replacingOccurrences(of: "\t", with: " ") + " "
        let patterns: [(String, String)] = [
            (#"\bsudo\b"#, "usa permisos de administrador (necesita su contraseña)"),
            (#"\brm\s+(-[a-z]*r[a-z]*f?[a-z]*|-[a-z]*f[a-z]*r[a-z]*)\s+(/|~|\$home|\*|\.\.?)(\s|/|$)"#, "borra todo su disco o su carpeta personal"),
            (#"\brm\s+(-[a-z]+\s+)*(/|~)(\s|$)"#, "borra todo su disco o su carpeta personal"),
            (#"\bmkfs\b|\bdiskutil\s+(erase|partition|zero)"#, "formatea un disco"),
            (#"\bdd\s+[^|]*\bof=/dev/"#, "escribe directo sobre un disco"),
            (#":\(\)\s*\{\s*:\|:&\s*\};:"#, "es una bomba de procesos"),
            (#">\s*/dev/(sd|disk|nvme)"#, "escribe directo sobre un disco"),
            (#"\b(shutdown|reboot|halt|poweroff)\b"#, "apaga o reinicia el Mac"),
            (#"\bchmod\s+-r\s+[0-7]{3,4}\s+(/|~)(\s|$)"#, "cambia los permisos de todo su disco"),
            (#"\b(curl|wget)\b[^|]*\|\s*(sudo\s+)?(sh|bash|zsh)\b"#, "descarga y ejecuta un programa sin revisarlo"),
        ]
        for (p, why) in patterns where c.range(of: p, options: .regularExpression) != nil {
            return "No ejecuto ese comando ni con su permiso, señor: \(why). Si de verdad lo necesita, córralo usted en la terminal."
        }
        return nil
    }

    // MARK: Tu respuesta

    /// Frases largas que TAMBIÉN son un sí (no solo «sí»): «haz lo que te pedí», «hazlo ya», «adelante con eso»… (el dictado a veces dice «has»).
    private static let yesPhrases = [
        " haz lo que te pedi ", " has lo que te pedi ", " haz lo que te pedia ", " haz lo que te dije ", " has lo que te dije ", " lo que te pedi ",
        " hazlo ya ", " hazlo ahora ", " hazlo por favor ", " si hazlo ", " si adelante ", " adelante con eso ", " adelante hazlo ", " si procede ",
        " procede ", " continua ", " continua con eso ", " ejecutalo ", " ejecutalo ya ", " correlo ", " dale hazlo ", " si dale ", " claro hazlo ",
        " si claro ", " por supuesto hazlo ", " si lo autorizo ", " si te autorizo ", " lo autorizo ", " autorizado hazlo ", " confirmo ", " si confirmo ",
        " haz eso ", " has eso ", " hazlo igual ", " hazlo de todas formas ", " igual hazlo ", " si igual ",
    ]
    private static let holdOn: Set<String> = ["pero", "antes", "primero", "mejor", "tambien", "ademas", "espera", "espere", "no"]

    /// Tu «sí» o «no» a una autorización. Una respuesta corta («sí», «hazlo», «sí, autorizo», «no») o una frase que de verdad dice que sí
    /// («haz lo que te pedí»). Una orden nueva («abre spotify», «qué hora es») no cuenta: cancela la pregunta y se atiende.
    public static func answer(_ text: String) -> MorningRoutine.YesNo? {
        if ProjectTalk.isPlainAnswer(text) {
            if let a = MorningRoutine.yesNo(text) { return a }
            let w = Set(MorningRoutine.words(text))
            if !w.isDisjoint(with: ["hazlo", "autorizo", "autoriza", "hagale", "haga", "vale", "correcto", "seguro", "supuesto", "obvio", "sip", "aja", "listo"]) { return .yes }
            if !w.isDisjoint(with: ["nop", "nope"]) { return .no }
        }
        let words = MorningRoutine.words(text)
        guard words.count <= 10, Set(words).isDisjoint(with: holdOn) else { return nil }
        let t = " " + words.joined(separator: " ") + " "
        return yesPhrases.contains(where: { t.contains($0) }) ? .yes : nil
    }

    // MARK: Cómo se oye lo que dices (dictado)

    /// «Get pool», «girlpool», «git pul» → «git pull». El dictado en español destroza las palabras de programación; esto las arregla
    /// ANTES de entender la frase. Solo cambia esas palabras.
    public static func normalizeDictation(_ text: String) -> String {
        var s = text
        let rules: [(String, String)] = [
            (#"(?i)\bgirl\s*pool\b"#, "git pull"),
            (#"(?i)\b(?:get|git|yit|guit|jit|gui|girl)\s+(?:pool|pull|pul|poll|pol|bull|pur|pulled)\b"#, "git pull"),
            // «Cloud Code», «Claudio Code», «Clod Code» → «Claude Code»; «a Cloud», «ese Cloud Cloud» → «Claude».
            (#"(?i)\b(?:cloud|claudio|claud|clod|clau|cloude|clawd|clo|clon)\s+(?:code|cod|coud|cold|kod|coot|court)\b"#, "Claude Code"),
            (#"(?i)\b(?:cloud|claudio|claud|clod)\s+(?:cloud|claudio|claude)\b"#, "Claude"),
            (#"(?i)\b(a|con|de|ese|el|este|al)\s+(?:cloud|claudio|claud|clod)\b"#, "$1 Claude"),
            (#"(?i)\b(?:get|yit|guit|jit|girl)\s+(status|commit|push|fetch|clone|diff|log|stash|checkout|branch|merge)\b"#, "git $1"),
            // Faltas al escribir «empecemos» / «comencemos» («empezemos», «empesemos», «empezamos»): es la misma orden.
            (#"(?i)\bem(?:pez|pes|pec)(?:emos|amos)\b"#, "empecemos"),
            (#"(?i)\bcom(?:enz|ens|enc)(?:emos|amos)\b"#, "comencemos"),
        ]
        for (p, r) in rules { s = s.replacingOccurrences(of: p, with: r, options: .regularExpression) }
        return s
    }

    // MARK: Lo que Jarvis dice

    public static func askOpenApp(_ name: String) -> String { "¿Abro «\(name)», señor? Dígame sí o no." }
    public static func appNotFound(_ name: String) -> String { "No encontré una app llamada «\(name)» en este Mac, señor." }
    public static func openedApp(_ name: String) -> String { "Listo, señor. Abrí «\(name)»." }
    public static func couldNotOpenApp(_ name: String) -> String { "No pude abrir «\(name)», señor." }

    public static func askRun(_ command: String, folder: String, inWarp: Bool) -> String {
        let where_ = (folder as NSString).lastPathComponent.isEmpty ? "su carpeta personal" : "la carpeta «\((folder as NSString).lastPathComponent)»"
        return "Voy a \(inWarp ? "abrir una terminal de Warp y escribir" : "ejecutar") en \(where_):\n\(command)\n¿Lo autoriza, señor? Dígame sí o no."
    }

    public static func askClaudeDirty(project: String, folders: [String]) -> String {
        let names = folders.map { ($0 as NSString).lastPathComponent }.joined(separator: ", ")
        return "Hay cambios sin guardar en «\(project)» (\(names)) y Claude podría pisarlos. Si quiere, guárdelos primero con un commit. ¿Lo autoriza igual, señor? Dígame sí o no."
    }

    public static func askClaudeGrant(project: String, commands: [String]) -> String {
        let list = commands.map { "• \($0)" }.joined(separator: "\n")
        return "A Claude en «\(project)» le negué estos comandos porque no están en su lista segura:\n\(list)\n¿Los autoriza para que siga con lo que estaba haciendo, señor? Dígame sí o no."
    }

    public static let declined = "Entendido, señor. No lo hago."
    public static let expired = "Esa autorización ya venció, señor. Pídamelo de nuevo."

    /// El resultado de un comando, para el chat: código, salida (recortada) y si se cortó por tiempo.
    public static func commandResult(_ command: String, status: Int32, output: String, timedOut: Bool) -> String {
        let out = output.trimmingCharacters(in: .whitespacesAndNewlines)
        let shown = out.count > 1500 ? String(out.suffix(1500)) + "" : out
        let cut = out.count > 1500 ? "(solo las últimas líneas)\n" : ""
        if timedOut {
            return "El comando tardó más de 2 minutos y lo detuve, señor: \(command)\(shown.isEmpty ? "" : "\n\(cut)\(shown)")\nSi es un servidor, pídamelo así: «ejecuta el comando \(command) en Warp»."
        }
        let head = status == 0 ? "Listo, señor. Terminó bien: \(command)" : "El comando terminó con error (código \(status)), señor: \(command)"
        return shown.isEmpty ? head + "\n(No imprimió nada.)" : "\(head)\n\(cut)\(shown)"
    }

    public static func warpOpened(_ command: String) -> String { "Listo, señor. Abrí una terminal de Warp y escribí: \(command)" }
    public static let warpFailed = "No pude abrir Warp, señor. Revise que esté instalado."
}
