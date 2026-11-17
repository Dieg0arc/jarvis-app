import Foundation

// MARK: - Protocolo de inicio de un proyecto («Vamos a empezar con Fingest»)
//
// En orden, sin saltarse pasos:
//   1) abre Claude Code en cada carpeta (backend y frontend, instancias independientes);
//   2) sincroniza cada repositorio con GitHub: busca cambios, mira `dev` y `main`, descarga lo que falta SOLO si es seguro
//      (sin cambios locales, sin conflictos, sin ramas separadas). Si algo puede perder trabajo, se DETIENE y pregunta;
//   3) levanta los servidores (solo después de sincronizar) y espera a que respondan;
//   4) abre la página local (solo cuando el servidor responde);
//   5) cuenta cómo quedó todo: rama y estado de cada repositorio, servidores, dirección abierta y avisos. Nunca finge.
// Aquí vive solo la lógica pura (decisiones y textos). Quien la usa ejecuta git y abre las cosas.

/// Cómo está un repositorio después de consultar GitHub (lo averigua la app con `git`).
public struct RepoReport: Equatable, Sendable {
    public var label: String                 // «Backend (Gestion)»
    public var folder: String
    public var isRepo = true
    public var branch: String?               // nil = cabeza suelta (sin rama)
    public var hasRemote = true              // tiene una rama remota con la que compararse
    public var fetchFailed = false
    public var dirty = false                 // cambios locales sin guardar
    public var conflicts = false             // conflictos de git pendientes
    public var behind = 0                    // cambios en GitHub que le faltan a la rama actual
    public var ahead = 0                     // commits suyos que GitHub no tiene
    public var pulled = 0                    // cuántos se integraron (avance rápido)
    public var pullFailed = false
    public var others: [BranchState] = []    // `dev` y `main` cuando no son la rama actual

    public struct BranchState: Equatable, Sendable {
        public var name: String
        public var behind: Int               // lo que le faltaba antes de actualizar
        public var updated: Bool             // se puso al día (avance rápido)
        public var diverged: Bool            // no se pudo sin riesgo: se deja como está
        public init(name: String, behind: Int, updated: Bool, diverged: Bool) {
            self.name = name; self.behind = behind; self.updated = updated; self.diverged = diverged
        }
    }

    public init(label: String, folder: String) { self.label = label; self.folder = folder }
}

public enum ProjectProtocol {
    public enum Decision: Equatable, Sendable {
        case upToDate
        case pull                              // seguro: sin cambios locales ni conflictos, solo le faltan commits
        case skip(String)                      // no se puede comparar (no es repositorio, no tiene remoto): se dice y se sigue
        case blocked(String)                   // podría perder trabajo: se detiene y se pregunta
    }

    /// Qué hacer con un repositorio. Lo único que se integra solo es un avance rápido en un árbol limpio.
    /// `explicit`: Diego pidió el pull él mismo («haz git pull»): los cambios locales ya no detienen (git se niega solo si chocan con lo que baja).
    public static func decide(_ r: RepoReport, explicit: Bool = false) -> Decision {
        guard r.isRepo else { return .skip("no es un repositorio de git") }
        if r.conflicts { return .blocked("tiene conflictos de git pendientes") }
        if r.fetchFailed { return .blocked("no pude consultar GitHub (¿sin internet o sin permiso?)") }
        guard r.branch != nil else { return .blocked("no está en ninguna rama (cabeza suelta)") }
        guard r.hasRemote else { return .skip("su rama no tiene una rama en GitHub con la que compararla") }
        if r.behind > 0 && r.dirty && !explicit { return .blocked("tiene cambios sin guardar y en GitHub hay \(plural(r.behind, "cambio nuevo", "cambios nuevos")); descargar podría pisarlos") }
        if r.behind > 0 && r.ahead > 0 { return .blocked("su rama y la de GitHub se separaron (\(plural(r.ahead, "commit suyo", "commits suyos")) y \(plural(r.behind, "de GitHub", "de GitHub")))") }
        if r.behind > 0 { return .pull }
        return .upToDate
    }

    static func plural(_ n: Int, _ one: String, _ many: String) -> String { n == 1 ? "1 \(one)" : "\(n) \(many)" }

    /// «Backend» para la terminal normal y «Frontend» para la llamada «front…».
    public static func role(of t: Terminal) -> String { t.nombre.lowercased().hasPrefix("front") ? "Frontend" : "Backend" }

    /// «Frontend (frontend_fingest)»: el rol y el nombre de la carpeta.
    public static func label(for t: Terminal) -> String {
        let name = (t.carpeta as NSString).standardizingPath.split(separator: "/").last.map(String.init) ?? t.carpeta
        return "\(role(of: t)) (\(name))"
    }

    /// Una terminal por carpeta distinta (el front tiene dos: Claude y el servidor, pero es un solo repositorio). Si una carpeta tiene
    /// terminales de los dos roles, manda el «front».
    public static func repoTargets(of p: Proyecto) -> [(label: String, folder: String)] {
        var out: [(String, String)] = []
        for t in p.terminales where !out.contains(where: { $0.1 == t.carpeta }) {
            let group = p.terminales.filter { $0.carpeta == t.carpeta }
            let lead = group.first { role(of: $0) == "Frontend" } ?? group[0]
            out.append((label(for: lead), t.carpeta))
        }
        return out
    }

    // MARK: Textos

    /// Una línea por repositorio, para el informe final y para el aviso de sincronización.
    public static func syncLine(_ r: RepoReport) -> String {
        var s = "\(r.label): "
        guard r.isRepo else { return s + "no es un repositorio de git, no pude sincronizarlo." }
        s += r.branch.map { "rama \($0)" } ?? "sin rama"
        if r.pullFailed {
            s += ", NO pude descargar los cambios nuevos\(r.dirty ? ": chocan con sus cambios locales sin guardar" : "")."
        } else if r.pulled > 0 {
            s += ", descargué \(plural(r.pulled, "cambio nuevo", "cambios nuevos")) de GitHub."
        } else { switch decide(r) {
        case .skip(let why): s += ", \(why)."
        case .blocked(let why): s += ", NO sincronizado: \(why)."
        case .pull: s += r.pullFailed ? ", NO pude descargar los cambios nuevos\(r.dirty ? ": chocan con sus cambios locales sin guardar" : "")." : ", descargué \(plural(r.pulled, "cambio nuevo", "cambios nuevos")) de GitHub."
        case .upToDate: s += ", al día con GitHub."
        } }
        if r.dirty && r.behind == 0 { s += " Tiene cambios locales sin guardar (no los toqué)." }
        if r.ahead > 0, r.behind == 0 { s += " Tiene \(plural(r.ahead, "commit", "commits")) que GitHub no tiene." }
        for b in r.others {
            if b.updated { s += " «\(b.name)» estaba \(plural(b.behind, "cambio", "cambios")) atrás y la puse al día." }
            else if b.diverged { s += " «\(b.name)» no la actualicé: se separó de GitHub." }
        }
        return s
    }

    /// Lo que dice cuando el protocolo se detiene antes de levantar los servidores.
    public static func blockedText(_ p: Proyecto, reports: [RepoReport]) -> String {
        let lines = reports.map { "• " + syncLine($0) }.joined(separator: "\n")
        return "Me detengo, señor: para no perder su trabajo no levanto «\(p.nombre)» sin su permiso.\n\(lines)\n¿Levanto los servidores igual, sin descargar nada? Dígame sí o no."
    }

    public static let blockedNo = "Entendido, señor. No levanto los servidores. Las terminales con Claude quedan abiertas."

    /// Estado de un servidor al terminar.
    public struct ServerReport: Equatable, Sendable {
        public var label: String
        public var command: String?          // nil = no sé cómo se inicia
        public var url: String?              // dirección con la que se comprobó, si la hay
        public var responding: Bool?         // nil = no se pudo comprobar (no se sabe su puerto)
        public var status: Int?              // código HTTP de la página, si respondió
        public init(label: String, command: String?, url: String? = nil, responding: Bool? = nil, status: Int? = nil) {
            self.label = label; self.command = command; self.url = url; self.responding = responding; self.status = status
        }
    }

    public static func serverLine(_ s: ServerReport) -> String {
        guard let cmd = s.command else {
            return "Servidor de \(s.label): no sé cómo se inicia (no tiene script «dev» ni «start»). Dígame el comando, por ejemplo «npm run dev», y lo guardo."
        }
        switch s.responding {
        case true?:
            let code = s.status.map { " (código \($0))" } ?? ""
            return "Servidor de \(s.label): lo inicié con «\(cmd)» y responde en \(s.url.map(ProjectTalk.display) ?? "su puerto")\(code)."
        case false?:
            return "Servidor de \(s.label): lo inicié con «\(cmd)» pero NO respondió en \(s.url.map(ProjectTalk.display) ?? "su puerto") después de 90 segundos. Revise su terminal."
        case nil:
            return "Servidor de \(s.label): lo inicié con «\(cmd)», pero no sé en qué puerto escucha y no pude comprobar que funcione."
        }
    }

    /// El informe final (paso 7): sincronización y rama de cada repositorio, servidores, dirección abierta y avisos.
    public static func finalReport(_ p: Proyecto, repos: [RepoReport], servers: [ServerReport], opened: String?, warnings: [String]) -> String {
        var lines = ["Listo, señor. Así quedó «\(p.nombre)»:"]
        lines += repos.map { "• " + syncLine($0) }
        lines += servers.map { "• " + serverLine($0) }
        if let o = opened { lines.append("• Abrí \(ProjectTalk.display(o)) en el navegador.") }
        else { lines.append("• No abrí el navegador: no hay un servidor del frontend comprobado.") }
        if !warnings.isEmpty { lines.append("Avisos: " + warnings.joined(separator: " ")) }
        return lines.joined(separator: "\n")
    }

    /// Lo primero que contesta, mientras trabaja.
    public static func startText(_ p: Proyecto, repoCount: Int) -> String {
        "Enseguida, señor. Empiezo «\(p.nombre)» con su protocolo: abro Claude Code en cada carpeta, reviso GitHub en \(plural(repoCount, "repositorio", "repositorios")), y solo después levanto los servidores y abro la página. Le cuento cómo queda."
    }
}
