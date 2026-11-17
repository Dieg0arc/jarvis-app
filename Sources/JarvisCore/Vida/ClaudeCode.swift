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
    /// Con tu «sí, autorizo» Claude puede usar CUALQUIER comando… menos lo de arriba y esto (matar procesos, tocar Docker de forma
    /// destructiva, publicar en internet, entrar a otros equipos, cambiar permisos). No es una muralla perfecta: es la segunda capa.
    public static let approvedExtraBlocked: [String] = [
        "Bash(kill:*)", "Bash(pkill:*)", "Bash(killall:*)", "Bash(launchctl:*)",
        "Bash(docker rm:*)", "Bash(docker rmi:*)", "Bash(docker system:*)", "Bash(docker volume:*)", "Bash(docker image prune:*)",
        "Bash(docker container prune:*)", "Bash(docker compose down:*)", "Bash(docker-compose down:*)",
        "Bash(vercel:*)", "Bash(npx vercel:*)", "Bash(netlify:*)", "Bash(ssh:*)", "Bash(scp:*)", "Bash(git remote:*)",
        "Bash(chmod:*)", "Bash(chown:*)", "Bash(dd:*)", "Bash(mkfs:*)",
    ]
    public static let maxBudgetUSD = 3
    /// Una conversación con Claude se retoma si es de hace menos de esto.
    public static let sessionLifetime: TimeInterval = 3 * 3600

    /// Los argumentos de `claude`. `resume` retoma la conversación anterior; `extraFolders` son otras carpetas del proyecto
    /// (el back, la carpeta de la materia…) que Claude puede leer y editar además de la carpeta de trabajo.
    /// `approved`: dijiste «sí, autorizo»: puede usar comandos (salvo los bloqueados, que siguen bloqueados).
    public static func arguments(prompt: String, resume: String?, extraFolders: [String], approved: Bool = false) -> [String] {
        let allowed = approved ? allowedTools + ["Bash"] : allowedTools
        let blocked = approved ? blockedTools + approvedExtraBlocked : blockedTools
        var a = ["-p", "--output-format", "json", "--permission-mode", "default",
                 "--allowedTools", allowed.joined(separator: ","),
                 "--disallowedTools", blocked.joined(separator: ","),
                 "--max-budget-usd", String(maxBudgetUSD)]
        if let resume, isValidSession(resume) { a += ["--resume", resume] }
        for f in extraFolders where ProjectBook.isValidPath(f) { a += ["--add-dir", f] }
        return a + ["--", prompt]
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
    public static func replyPrompt(_ reply: String, approved: Bool = false) -> String {
        let permiso = approved ? " Diego te AUTORIZA a usar comandos del terminal para esto (servidor, Docker, pruebas…), pero nunca borrar, usar sudo, guardar cambios en git ni publicar nada en internet." : ""
        return "Diego responde: \(reply)\n\nHaz lo que te dice.\(permiso) \(rules)"
    }

    // MARK: Lo que contesta

    public struct Result: Equatable, Sendable {
        public let text: String
        public let session: String?
        public let failed: Bool
        /// Herramientas que se le negaron (por ejemplo «Bash» si quiso borrar algo).
        public let denied: [String]
        public let costUSD: Double?

        public init(text: String, session: String? = nil, failed: Bool = false, denied: [String] = [], costUSD: Double? = nil) {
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
        return Result(text: text, session: session, failed: obj["is_error"] as? Bool ?? false,
                      denied: unique, costUSD: obj["total_cost_usd"] as? Double)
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
        let need = r.denied.isEmpty ? "" : " Necesitó comandos que no le dejé usar; dígame si autoriza."
        return "Señor, Claude terminó en \(project). \(out)\(need) ¿Qué le digo?"
    }

    /// Lo que se agrega al chat cuando a Claude se le negó algo (por ejemplo, borrar).
    public static func deniedNote(_ r: Result) -> String? {
        r.denied.isEmpty ? nil : "A Claude le negué usar comandos (\(r.denied.joined(separator: ", "))) que no están en su lista segura. Si quiere que los use, dígame «sí, autorizo»: así puede correr el servidor, Docker y pruebas, pero nunca borrar, usar sudo, guardar cambios en git ni publicar en internet."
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
