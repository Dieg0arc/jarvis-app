import Foundation

/// Jarvis como jefe de Claude Code: le pasa lo que pides, espera su respuesta y te la cuenta. Aquí vive la parte PURA
/// (los argumentos del comando, el texto que se le escribe y cómo se lee lo que contesta); quien lo ejecuta es la app.
///
/// Seguridad: el comando es `claude -p` (sin shell: lo que digas va como UN argumento, nunca se interpreta). Claude puede
/// leer, buscar, EDITAR y crear archivos y correr pruebas, pero NO borrar, ni hacer commit/push/reset, ni usar `sudo`:
/// esos comandos están bloqueados de forma explícita. Gasto máximo por encargo: `maxBudgetUSD`.
public enum ClaudeCode {
    /// Lo que Claude puede hacer sin preguntar (en segundo plano no hay a quién preguntar: lo que no esté aquí se niega).
    public static let allowedTools: [String] = [
        "Read", "Grep", "Glob", "Edit", "Write",
        "Bash(npm test:*)", "Bash(npm run test:*)", "Bash(npm run build:*)", "Bash(npm run lint:*)", "Bash(npx vitest:*)",
        "Bash(git status:*)", "Bash(git diff:*)", "Bash(git log:*)",
    ]
    /// Lo que NUNCA puede hacer, aunque se lo pidas (borrar, guardar/subir cambios a git, ser administrador).
    public static let blockedTools: [String] = [
        "Bash(rm:*)", "Bash(rmdir:*)", "Bash(sudo:*)", "Bash(git push:*)", "Bash(git commit:*)", "Bash(git reset:*)",
        "Bash(git checkout:*)", "Bash(git clean:*)", "Bash(git rebase:*)", "Bash(git stash:*)",
    ]
    // AUTORIZACIÓN (17-nov-2026, orden de Diego: «dele permisos siempre y cuando YO autorice»): `Bash` NUNCA queda abierto. Cuando a Claude
    // se le niega un comando, Jarvis te lo muestra EXACTO y solo con tu sí se agrega ESE comando (y ningún otro) a esa ejecución.
    // Lo de `blockedTools` (borrar, sudo, commit/push…) sigue bloqueado aunque lo autorices.
    public static let maxBudgetUSD = 3
    /// Una conversación con Claude se retoma si es de hace menos de esto.
    public static let sessionLifetime: TimeInterval = 3 * 3600

    /// Los argumentos de `claude`. `resume` retoma la conversación anterior; `extraFolders` son otras carpetas del proyecto
    /// (el back, la carpeta de la materia…) que Claude puede leer y editar además de la carpeta de trabajo.
    /// Nunca lleva `Bash` abierto ni `acceptEdits`: no hay forma de ampliar los permisos desde fuera.
    public static func arguments(prompt: String, resume: String?, extraFolders: [String], grants: [String] = []) -> [String] {
        let granted = grants.filter(isGrantable).map { "Bash(\($0))" }       // cada comando autorizado, EXACTO (no «:*»)
        var a = ["-p", "--output-format", "stream-json", "--verbose", "--permission-mode", "default",
                 "--allowedTools", (allowedTools + granted).joined(separator: ","),
                 "--disallowedTools", blockedTools.joined(separator: ","),
                 "--max-budget-usd", String(maxBudgetUSD)]
        if let resume, isValidSession(resume) { a += ["--resume", resume] }
        for f in extraFolders where ProjectBook.isValidPath(f) { a += ["--add-dir", f] }
        return a + ["--", prompt]
    }

    /// Un comando que se puede autorizar: una línea, sin paréntesis ni comodines (romperían la regla), y que no sea de lo vetado.
    public static func isGrantable(_ cmd: String) -> Bool {
        guard ActionTalk.isCommandLike(cmd), cmd.count <= 200, !cmd.contains("("), !cmd.contains(")"), !cmd.contains("*"),
              !cmd.contains(","), ActionTalk.refusal(for: cmd) == nil else { return false }
        let c = cmd.lowercased()
        return !blockedTools.contains { b in
            let prefix = b.replacingOccurrences(of: "Bash(", with: "").replacingOccurrences(of: ":*)", with: "")
            return c == prefix || c.hasPrefix(prefix + " ")
        }
    }

    /// Lo que se le dice a Claude después de autorizar comandos: sigue con lo que hacía y puede usarlos.
    public static func grantPrompt(_ commands: [String]) -> String {
        "Diego autorizó estos comandos exactos: \(commands.joined(separator: " ; ")). Continúa con lo que estabas haciendo y úsalos. \(rules)"
    }

    /// Un identificador de conversación de Claude es un UUID: nada más se acepta.
    public static func isValidSession(_ s: String) -> Bool {
        s.range(of: #"^[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}$"#, options: .regularExpression) != nil
    }

    // MARK: Lo que se le escribe a Claude

    private static let rules = "No borres archivos, no hagas commit ni push. Responde en español, en máximo 6 frases cortas, sin código ni listas (se lee en voz alta): qué hiciste o encontraste y qué propones después."

    /// Primer mensaje: le explica quién pide y qué hacer. «Haz lo que se te pide»: si es analizar, solo analiza; si es editar o probar, lo hace.
    public static func firstPrompt(project: String, request: String) -> String {
        "Trabajas para Diego en su proyecto «\(project)». Haz exactamente lo que se te pide: si es analizar o revisar, NO cambies archivos, cuenta qué encontraste y qué propones; si es editar, arreglar o probar, hazlo. \(rules)\n\nPetición de Diego: \(request)"
    }

    /// Respuesta de Diego a lo que Claude contó («sí, haz eso y eso»): sigue la misma conversación.
    public static func replyPrompt(_ reply: String) -> String {
        "Diego responde: \(reply)\n\nHaz lo que te dice. \(rules)"
    }

    // MARK: Árbol sucio (WP0.1b): no se delega sobre trabajo sin guardar

    /// `git status --porcelain` con algo escrito = hay cambios sin confirmar (modificados, nuevos o borrados).
    public static func hasUncommittedChanges(porcelain: String) -> Bool {
        !porcelain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Los comandos que Claude necesita y que Jarvis SÍ puede autorizar (y los que no).
    public static func grantable(_ r: Result) -> (ok: [String], refused: [String]) {
        (r.deniedCommands.filter(isGrantable), r.deniedCommands.filter { !isGrantable($0) })
    }

    // MARK: Lo que contesta

    public struct Result: Equatable, Sendable {
        public let text: String
        public let session: String?
        public let failed: Bool
        /// Herramientas que se le negaron (por ejemplo «Bash» si quiso borrar algo).
        public let denied: [String]
        public let costUSD: Double?
        /// Los comandos EXACTOS de `Bash` que se le negaron (hasta 5), para pedirte autorización.
        public let deniedCommands: [String]

        public init(text: String, session: String? = nil, failed: Bool = false, denied: [String] = [], costUSD: Double? = nil,
                    deniedCommands: [String] = []) {
            self.deniedCommands = deniedCommands
            self.text = text
            self.session = session
            self.failed = failed
            self.denied = denied
            self.costUSD = costUSD
        }
    }

    /// Lee la respuesta JSON de `claude -p --output-format json`. nil si no es esa respuesta.
    public static func parse(_ data: Data) -> Result? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              obj["type"] as? String == "result" else { return nil }
        let text = (obj["result"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let session = (obj["session_id"] as? String).flatMap { isValidSession($0) ? $0 : nil }
        let denials = (obj["permission_denials"] as? [[String: Any]] ?? []).compactMap { $0["tool_name"] as? String }
        var seen = Set<String>()
        let unique = denials.filter { seen.insert($0).inserted }
        var cmds: [String] = []
        for d in obj["permission_denials"] as? [[String: Any]] ?? [] where d["tool_name"] as? String == "Bash" {
            if let c = (d["tool_input"] as? [String: Any])?["command"] as? String {
                let one = c.trimmingCharacters(in: .whitespacesAndNewlines)
                if !one.isEmpty, !cmds.contains(one), cmds.count < 5 { cmds.append(one) }
            }
        }
        return Result(text: text, session: session, failed: obj["is_error"] as? Bool ?? false,
                      denied: unique, costUSD: obj["total_cost_usd"] as? Double, deniedCommands: cmds)
    }

    // MARK: Claude a la vista (una pestaña de Warp con Claude Code interactivo)

    /// Lo que Jarvis escribe en una pestaña de Warp para que Claude Code arranque YA con tu encargo: `claude -- 'tu encargo'`.
    /// Ahí tú lo ves trabajar y puedes escribirle; los permisos los decides tú en esa pestaña (Claude te pregunta ahí).
    /// El texto va entre comillas simples escapadas (no puede salirse de ellas) y sin saltos ni caracteres de control.
    public static func interactiveCommand(project: String, request: String) -> String? {
        guard let clean = ProjectTalk.cleanPrompt("Trabajas en el proyecto «\(project)». \(String(request.prefix(900)))") else { return nil }
        let quoted = "'" + clean.replacingOccurrences(of: "'", with: "'\\''") + "'"
        let cmd = "claude -- \(quoted)"
        return cmd.count <= maxInteractiveCommand ? cmd : nil
    }
    public static let maxInteractiveCommand = 1200

    // MARK: Claude en vivo (lo que le dices y lo que hace y responde, mientras trabaja)

    /// Un paso de Claude mientras trabaja (la salida `stream-json` de `claude -p`, una línea por evento).
    public enum StreamEvent: Equatable, Sendable {
        case text(String)               // lo que Claude dice
        case tool(String)               // «lee package.json», «edita Login.tsx», «pide correr: npm run dev»
        case result(Result)             // el final (con la sesión, el costo y lo que se le negó)
    }

    /// Lee UNA línea de la salida en vivo. Una línea puede traer varios pasos. Lo que no se entiende se ignora.
    public static func parseStreamLine(_ line: String) -> [StreamEvent] {
        guard let data = line.data(using: .utf8), let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = obj["type"] as? String else { return [] }
        switch type {
        case "result":
            return parse(data).map { [.result($0)] } ?? []
        case "assistant":
            let content = (obj["message"] as? [String: Any])?["content"] as? [[String: Any]] ?? []
            return content.compactMap { c -> StreamEvent? in
                switch c["type"] as? String {
                case "text":
                    let t = (c["text"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    return t.isEmpty ? nil : .text(t)
                case "tool_use":
                    return .tool(toolSummary(name: c["name"] as? String ?? "", input: c["input"] as? [String: Any] ?? [:]))
                default: return nil
                }
            }
        default:
            return []
        }
    }

    /// «lee package.json»: qué hace Claude, en español y sin rutas completas (solo el nombre del archivo).
    public static func toolSummary(name: String, input: [String: Any]) -> String {
        func file(_ key: String) -> String { ((input[key] as? String) ?? "").split(separator: "/").last.map(String.init) ?? "un archivo" }
        switch name {
        case "Read": return "lee \(file("file_path"))"
        case "Edit", "MultiEdit": return "edita \(file("file_path"))"
        case "Write": return "escribe \(file("file_path"))"
        case "Grep": return "busca «\(short((input["pattern"] as? String) ?? "", 60))»"
        case "Glob": return "busca archivos «\(short((input["pattern"] as? String) ?? "", 60))»"
        case "Bash": return "corre: \(short(((input["command"] as? String) ?? "").replacingOccurrences(of: "\n", with: " "), 160))"
        case "": return "trabaja"
        default: return "usa \(name)"
        }
    }

    /// Una línea corta para el chat (en vivo). nil si el evento no se muestra.
    public static func liveLine(_ e: StreamEvent) -> String? {
        switch e {
        case .text(let t): return "Claude dice: " + short(t.replacingOccurrences(of: "\n", with: " "), 220)
        case .tool(let s): return "• Claude \(s)"
        case .result: return nil
        }
    }

    /// El texto del chat en vivo: lo que Jarvis le dijo y los últimos pasos (hasta 12; el resto va en la pestaña de Warp).
    public static func liveText(project: String, said: String, lines: [String], finished: Bool) -> String {
        let shown = lines.suffix(12)
        let more = lines.count > 12 ? "… (\(lines.count - 12) pasos antes)\n" : ""
        let head = finished ? "Claude terminó de trabajar en «\(project)»" : "Claude está trabajando en «\(project)»"
        return "\(head). Usted le dijo: «\(short(said, 200))»\n\(more)" + shown.joined(separator: "\n")
            + (finished ? "" : "\nPara intervenir: «para a Claude» o «dile a Claude que…».")
    }

    // Lo que se escribe en el registro en vivo (la pestaña de Warp lo muestra con `tail -F`). Texto completo, no recortado.
    public static func logHeader(project: String, prompt: String) -> String {
        "\n━━━━ JARVIS → CLAUDE (\(project)) ━━━━\n\(prompt)\n━━━━ CLAUDE ━━━━"
    }
    public static func logLine(_ e: StreamEvent) -> String? {
        switch e {
        case .text(let t): return "Claude: " + short(t, 3000)
        case .tool(let s): return "  · Claude \(s)"
        case .result(let r):
            let cost = r.costUSD.map { String(format: " (≈ %.2f USD)", $0) } ?? ""
            let denied = r.deniedCommands.isEmpty ? "" : "\n  ! Se le negó: " + r.deniedCommands.joined(separator: " ; ")
            return "━━━━ " + (r.failed ? "CLAUDE NO PUDO TERMINAR" : "CLAUDE TERMINÓ") + cost + " ━━━━" + denied
        }
    }

    // MARK: Lo que Jarvis cuenta

    /// El mensaje del chat: lo que Claude dijo, completo (hasta 1.500 caracteres).
    public static func chatText(project: String, _ r: Result) -> String {
        if r.failed || r.text.isEmpty {
            return "Claude no pudo terminar en «\(project)», señor." + (r.text.isEmpty ? "" : "\n" + short(r.text, 600))
        }
        return "Claude terminó en «\(project)», señor:\n\(short(r.text, 1500))"
    }

    /// Lo que se dice en voz alta: las primeras frases (no se lee un testamento) y la pregunta de qué sigue.
    public static func spoken(project: String, _ r: Result) -> String {
        if r.failed || r.text.isEmpty { return "Claude no pudo terminar en \(project), señor. Mire el chat." }
        var out = ""
        for s in sentences(r.text) {
            if out.count + s.count > 450 && !out.isEmpty { break }
            out += (out.isEmpty ? "" : " ") + s
        }
        let need = r.denied.isEmpty ? "" : " Necesitó comandos que no le dejé usar; los detallo en el chat."
        return "Señor, Claude terminó en \(project). \(out)\(need) ¿Qué le digo?"
    }

    /// Lo que se agrega al chat cuando a Claude se le negó algo (por ejemplo, borrar).
    public static func deniedNote(_ r: Result) -> String? {
        guard !r.denied.isEmpty else { return nil }
        // Si hay comandos exactos que se pueden autorizar, Jarvis los pregunta aparte (ver `ActionTalk.askClaudeGrant`).
        if !grantable(r).ok.isEmpty { return nil }
        return "A Claude le negué usar comandos (\(r.denied.joined(separator: ", "))) que están vetados (borrar, administrador, commit o push), señor. Esos no los habilito ni con su permiso: córralos usted en la terminal."
    }

    static func sentences(_ s: String) -> [String] {
        let flat = s.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "`", with: "").replacingOccurrences(of: "*", with: "")
        var out: [String] = []
        var cur = ""
        for ch in flat {
            cur.append(ch)
            if ".!?".contains(ch) { out.append(cur.trimmingCharacters(in: .whitespaces)); cur = "" }
        }
        let rest = cur.trimmingCharacters(in: .whitespaces)
        if !rest.isEmpty { out.append(rest) }
        return out.filter { !$0.isEmpty }
    }

    static func short(_ s: String, _ n: Int) -> String { s.count > n ? String(s.prefix(n)) + "…" : s }
}
