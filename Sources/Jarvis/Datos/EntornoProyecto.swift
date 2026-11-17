import Foundation
import JarvisCore

/// Abre el entorno de un proyecto: una pestaña de Warp por terminal (con su carpeta y sus comandos), los archivos
/// (PDF…) y, cuando el servidor responde, la dirección local. Todo sale de `proyectos.json`, que escribiste tú.
///
/// Seguridad: nada de lo que se diga se ejecuta. Los comandos son SOLO los de `ProjectBook.allowedCommands`; las carpetas
/// y archivos tienen que existir DENTRO de tu carpeta personal; los archivos solo se abren si son documentos o imágenes
/// (nunca programas ni scripts). Warp recibe un «Tab Config» que Jarvis escribe en `~/.warp/tab_configs/jarvis_*.toml`.
enum ProjectLauncher {
    /// Tipos de archivo que se pueden abrir con su aplicación de siempre.
    static let openableExtensions: Set<String> = ["pdf", "md", "txt", "docx", "doc", "xlsx", "pptx", "csv", "png", "jpg", "jpeg", "svg"]

    static var home: String { FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path }
    static var warpDir: URL { URL(fileURLWithPath: home).appendingPathComponent(".warp/tab_configs") }
    /// Solo para pruebas (JARVIS_SIN_ABRIR=1): no abre nada de verdad, solo anota qué habría abierto.
    static var simulated: Bool { ProcessInfo.processInfo.environment["JARVIS_SIN_ABRIR"] != nil }

    // MARK: Qué hay en una ruta

    /// Carpeta, archivo que se puede abrir, o nada. Solo cuenta lo que está dentro de tu carpeta personal.
    static func inspect(_ path: String) -> PathKind {
        guard ProjectBook.isValidPath(path) else { return .missing }
        let url = URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath()
        guard url.path.hasPrefix(home + "/") else { return .missing }
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) else { return .missing }
        if isDir.boolValue { return .folder(hasDevScript: hasDevScript(url.appendingPathComponent("package.json"))) }
        return openableExtensions.contains(url.pathExtension.lowercased()) ? .file : .missing
    }

    /// ¿El `package.json` tiene el script «dev»? (solo se miran los nombres de los scripts)
    static func hasDevScript(_ packageJSON: URL) -> Bool {
        guard let data = try? Data(contentsOf: packageJSON),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let scripts = obj["scripts"] as? [String: Any] else { return false }
        return scripts["dev"] != nil
    }

    // MARK: Qué comando levanta cada carpeta («corre el proyecto»)

    /// El comando que necesita una carpeta AHORA: se lee su `package.json` (solo los nombres de los scripts) y sus archivos «lock».
    /// nil si no es un proyecto de Node con script «dev» o «start». Solo devuelve comandos de la lista cerrada.
    static func serverCommand(in folder: String) -> String? {
        guard case .folder = inspect(folder) else { return nil }
        let url = URL(fileURLWithPath: folder)
        guard let data = try? Data(contentsOf: url.appendingPathComponent("package.json")),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let scripts = obj["scripts"] as? [String: Any] else { return nil }
        let locks = Set(["pnpm-lock.yaml", "yarn.lock", "bun.lockb", "bun.lock"].filter {
            FileManager.default.fileExists(atPath: url.appendingPathComponent($0).path)
        })
        return ProjectTalk.serverCommand(scripts: Set(scripts.keys), lockfiles: locks)
    }

    /// Cuándo se abrieron las terminales de cada proyecto (para no duplicar servidores si lo pides dos veces seguidas).
    nonisolated(unsafe) private static var terminalsOpenedAt: [String: Date] = [:]
    static let doubleOpenWindow: TimeInterval = 180

    static func terminalsOpenedRecently(_ project: String) -> Bool {
        guard let at = terminalsOpenedAt[project] else { return false }
        return Date().timeIntervalSince(at) < doubleOpenWindow
    }
    static func markTerminalsOpened(_ project: String) { terminalsOpenedAt[project] = Date() }
    /// Solo para pruebas: olvida cuándo se abrieron las terminales.
    static func resetOpenedForTests() { terminalsOpenedAt = [:] }

    /// El texto del script «dev» (o «start») de una carpeta, para deducir en qué puerto va a quedar.
    static func devScript(in folder: String) -> String? {
        guard case .folder = inspect(folder),
              let data = try? Data(contentsOf: URL(fileURLWithPath: folder).appendingPathComponent("package.json")),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let scripts = obj["scripts"] as? [String: Any] else { return nil }
        return (scripts["dev"] as? String) ?? (scripts["start"] as? String)
    }

    /// La página local más probable de un proyecto que no la tiene guardada: la del primer servidor cuyo script lo delata.
    static func guessLocal(for project: Proyecto) -> String? {
        for t in serverTerminals(of: project) {
            if let script = devScript(in: t.carpeta), let guess = ProjectTalk.guessLocal(devScript: script) { return guess }
        }
        return nil
    }

    /// Una terminal por carpeta que levanta un servidor, con el comando detectado hoy (o el que ya tenía guardado, si no se detecta).
    /// La terminal que solo tiene «claude» no cuenta como servidor.
    static func serverTerminals(of project: Proyecto) -> [Terminal] {
        var folders: [String] = []
        for t in project.terminales where !folders.contains(t.carpeta) { folders.append(t.carpeta) }
        var out: [Terminal] = []
        for folder in folders {
            guard case .folder = inspect(folder) else { continue }
            let group = project.terminales.filter { $0.carpeta == folder }
            let saved = group.flatMap(\.comandos).first { $0 != "claude" && ProjectBook.allowedCommands.contains($0) }
            guard let command = serverCommand(in: folder) ?? saved else { continue }
            let named = group.first { $0.comandos.contains { $0 != "claude" } }?.nombre
            let name = named ?? (group[0].nombre + " servidor")
            let terminal = Terminal(nombre: name, carpeta: folder, comandos: [command])
            if ProjectBook.isValidTerminal(terminal) { out.append(terminal) }
        }
        return out
    }

    // MARK: Terminales (Warp)

    /// «Fingest» + «front servidor» → «jarvis_fingest_front_servidor» (solo letras, números y guion bajo).
    static func tabConfigName(project: String, terminal: Terminal) -> String {
        func slug(_ s: String) -> String {
            let folded = s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es")).lowercased()
            let mapped = folded.map { $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : "_" }
            return String(mapped).split(separator: "_").joined(separator: "_")
        }
        return "jarvis_\(slug(project))_\(slug(terminal.nombre))"
    }

    /// El archivo de Warp para una terminal (mismo formato que tus «Tab Configs»): carpeta + comandos de la lista cerrada.
    static func tabConfigText(name: String, terminal: Terminal) -> String? {
        guard ProjectBook.isValidTerminal(terminal) else { return nil }
        let commands = terminal.comandos.map { "\"\($0)\"" }.joined(separator: ", ")
        return """
        name = "\(name)"

        [[panes]]
        id = "main"
        type = "terminal"
        directory = "\(terminal.carpeta)"
        commands = [\(commands)]

        """
    }

    /// Abre una pestaña de Warp por terminal. Devuelve cuántas va a abrir; la apertura va espaciada (0,9 s) en segundo plano.
    static func openTerminals(of project: Proyecto) -> Int {
        let usable: [(name: String, terminal: Terminal)] = project.terminales.compactMap { t in
            guard case .folder = inspect(t.carpeta) else { return nil }   // la carpeta tiene que existir (y ser tuya)
            return (tabConfigName(project: project.nombre, terminal: t), t)
        }
        guard !usable.isEmpty else { return 0 }
        if simulated {
            RoutineConfig.abiertoEnPruebas.append(contentsOf: usable.map { "terminal:\($0.terminal.nombre)" })
            return usable.count
        }
        let fm = FileManager.default
        guard fm.fileExists(atPath: "/Applications/Warp.app"),
              (try? fm.createDirectory(at: warpDir, withIntermediateDirectories: true)) != nil else { return 0 }
        var ready: [String] = []
        for item in usable {
            guard let text = tabConfigText(name: item.name, terminal: item.terminal),
                  (try? text.write(to: warpDir.appendingPathComponent("\(item.name).toml"), atomically: true, encoding: .utf8)) != nil
            else { continue }
            ready.append(item.name)
        }
        Task.detached {
            for name in ready {
                run("/usr/bin/open", ["warp://tab_config/\(name)"])
                try? await Task.sleep(nanoseconds: 900_000_000)
            }
        }
        return ready.count
    }

    // MARK: Un comando que Diego autorizó (pestaña de Warp)

    /// Abre una pestaña de Warp en `folder` y escribe `command` (ya autorizado por Diego, tal cual se le mostró). Una línea, sin comillas
    /// sueltas: se escapa para el archivo de Warp.
    static func openAdHocTerminal(command: String, folder: String, name: String = "jarvis_comando", maxLength: Int = 300) -> Bool {
        guard ActionTalk.isCommandLike(command, maxLength: maxLength) else { return false }
        if folder != home { guard case .folder = inspect(folder) else { return false } }          // tu carpeta personal vale; otra carpeta tiene que existir y ser tuya
        if simulated { RoutineConfig.abiertoEnPruebas.append("terminal-comando:\(command)"); return true }
        let fm = FileManager.default
        guard fm.fileExists(atPath: "/Applications/Warp.app"), (try? fm.createDirectory(at: warpDir, withIntermediateDirectories: true)) != nil else { return false }
        func esc(_ s: String) -> String { s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") }
        let text = "name = \"\(name)\"\n\n[[panes]]\nid = \"main\"\ntype = \"terminal\"\ndirectory = \"\(esc(folder))\"\ncommands = [\"\(esc(command))\"]\n"
        guard (try? text.write(to: warpDir.appendingPathComponent("\(name).toml"), atomically: true, encoding: .utf8)) != nil else { return false }
        run("/usr/bin/open", ["warp://tab_config/\(name)"])
        return true
    }

    // MARK: Claude Code con una instrucción

    /// Dónde corre Claude Code en un proyecto: la terminal que ya lo arranca (el «front»), si no una llamada «front…», si no la primera
    /// con carpeta. La carpeta tiene que existir (y ser tuya).
    static func claudeTerminal(of project: Proyecto) -> Terminal? {
        let usable = project.terminales.filter { if case .folder = inspect($0.carpeta) { return true } else { return false } }
        return usable.first { $0.comandos.contains("claude") }
            ?? usable.first { $0.nombre.lowercased().hasPrefix("front") }
            ?? usable.first
    }

    /// Las carpetas donde trabaja Claude: la de trabajo (donde corre) y las demás del proyecto (el back, la carpeta de la
    /// materia…), solo las que existen y son tuyas. nil si el proyecto no tiene ninguna carpeta.
    static func claudeFolders(of project: Proyecto) -> (work: String, extra: [String])? {
        guard let t = claudeTerminal(of: project) else { return nil }
        var extra: [String] = []
        for other in project.terminales.map(\.carpeta) where other != t.carpeta && !extra.contains(other) {
            if case .folder = inspect(other) { extra.append(other) }
        }
        return (t.carpeta, extra)
    }

    // MARK: Archivos

    /// Abre los archivos del proyecto con su aplicación de siempre (PDF → Vista Previa…). Devuelve cuántos abrió.
    static func openFiles(_ paths: [String]) -> Int {
        let usable = paths.filter { if case .file = inspect($0) { return true } else { return false } }
        if simulated {
            RoutineConfig.abiertoEnPruebas.append(contentsOf: usable.map { "archivo:\($0)" })
            return usable.count
        }
        for p in usable { run("/usr/bin/open", [p]) }
        return usable.count
    }

    // MARK: Servidor local

    /// Espera a que el servidor de tu computador responda (cualquier respuesta cuenta). Hasta `seconds` segundos.
    static func waitForServer(_ local: String, seconds: Int = 90) async -> Bool {
        guard ProjectBook.isValidLocal(local), let url = URL(string: local) else { return false }
        var request = URLRequest(url: url)
        request.timeoutInterval = 2
        request.cachePolicy = .reloadIgnoringLocalCacheData
        for _ in 0..<seconds {
            if let (_, response) = try? await URLSession.shared.data(for: request), response is HTTPURLResponse { return true }
            try? await Task.sleep(nanoseconds: 1_000_000_000)
        }
        return false
    }

    /// El código con el que responde una página local (200, 404…), para contarlo en el informe. nil si no respondió.
    static func httpStatus(_ local: String) async -> Int? {
        guard ProjectBook.isValidLocal(local), let url = URL(string: local) else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 5
        request.cachePolicy = .reloadIgnoringLocalCacheData
        guard let (_, response) = try? await URLSession.shared.data(for: request) else { return nil }
        return (response as? HTTPURLResponse)?.statusCode
    }

    // MARK: Utilidad

    @discardableResult
    static func run(_ tool: String, _ args: [String]) -> Bool {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        return (try? p.run()) != nil
    }
}
