import Foundation
import JarvisCore

/// Sincroniza un repositorio con GitHub para el protocolo de inicio. Solo usa `git` (sin shell, sin texto tuyo en los comandos):
/// consulta (`fetch`, `status`, `rev-list`…) y UNA escritura segura: avance rápido (`merge --ff-only`), nunca con cambios locales,
/// conflictos ni ramas separadas. Nunca hace `reset`, `checkout`, `stash`, `pull` con fusión, ni `push`. Si algo falla, lo dice.
enum GitSync {
    private static let git = "/usr/bin/git"

    private struct Result { var status: Int32; var out: String }

    /// Corre `git -C <carpeta> …` con tiempo límite. Nunca pide contraseña (si GitHub la pide, falla en vez de quedarse esperando).
    private static func run(_ folder: String, _ args: [String], timeout: TimeInterval = 15) -> Result {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: git)
        p.arguments = ["-C", folder] + args
        var env = ProcessInfo.processInfo.environment
        env["GIT_TERMINAL_PROMPT"] = "0"
        env["GIT_OPTIONAL_LOCKS"] = "0"
        p.environment = env
        p.standardInput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        let pipe = Pipe()
        p.standardOutput = pipe
        do { try p.run() } catch { return Result(status: -1, out: "") }
        let killer = DispatchWorkItem { if p.isRunning { p.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: killer)
        let data = (try? pipe.fileHandleForReading.readToEnd()) ?? Data()
        p.waitUntilExit()
        killer.cancel()
        if p.terminationReason == .uncaughtSignal { return Result(status: -2, out: "") }     // se cortó por tiempo
        return Result(status: p.terminationStatus, out: String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// Consulta GitHub y mira cómo está el repositorio. No cambia nada (salvo traer los datos de GitHub y poner al día `dev`/`main`
    /// cuando NO son la rama actual y basta un avance rápido).
    nonisolated static func inspect(folder: String, label: String, fetch: Bool = true) -> RepoReport {
        var r = RepoReport(label: label, folder: folder)
        guard run(folder, ["rev-parse", "--is-inside-work-tree"]).out == "true" else { r.isRepo = false; return r }
        let branch = run(folder, ["branch", "--show-current"]).out
        r.branch = branch.isEmpty ? nil : branch

        if fetch {
            let f = run(folder, ["fetch", "--all", "--prune"], timeout: 60)
            if f.status != 0 { r.fetchFailed = true }
        }
        let st = run(folder, ["status", "--porcelain"])
        if st.status != 0 { r.dirty = true } else {
            r.dirty = ClaudeCode.hasUncommittedChanges(porcelain: st.out)
            let conflictCodes: Set<String> = ["UU", "AA", "DD", "AU", "UA", "DU", "UD"]
            r.conflicts = st.out.split(separator: "\n").contains { conflictCodes.contains(String($0.prefix(2))) }
        }
        if run(folder, ["rev-parse", "-q", "--verify", "MERGE_HEAD"]).status == 0 { r.conflicts = true }

        // Contra qué compararse: la rama remota que sigue, o origin/<rama>.
        if let b = r.branch {
            var upstream = run(folder, ["rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{u}"])
            if upstream.status != 0 { upstream = run(folder, ["rev-parse", "--verify", "-q", "origin/\(b)"]).status == 0 ? Result(status: 0, out: "origin/\(b)") : upstream }
            if upstream.status == 0, !upstream.out.isEmpty {
                let c = run(folder, ["rev-list", "--left-right", "--count", "HEAD...\(upstream.out)"]).out.split(whereSeparator: { $0 == "\t" || $0 == " " })
                if c.count == 2, let a = Int(c[0]), let bh = Int(c[1]) { r.ahead = a; r.behind = bh } else { r.hasRemote = false }
            } else { r.hasRemote = false }
        } else { r.hasRemote = false }

        // `dev` y `main`: si no son la rama actual y están atrás, se ponen al día solo con avance rápido.
        for name in ["dev", "main"] where name != r.branch {
            guard run(folder, ["rev-parse", "--verify", "-q", "refs/heads/\(name)"]).status == 0,
                  run(folder, ["rev-parse", "--verify", "-q", "refs/remotes/origin/\(name)"]).status == 0 else { continue }
            let behind = Int(run(folder, ["rev-list", "--count", "\(name)..origin/\(name)"]).out) ?? 0
            guard behind > 0 else { continue }
            let ok = run(folder, ["fetch", "origin", "\(name):\(name)"], timeout: 60).status == 0     // git solo lo acepta si es avance rápido
            r.others.append(.init(name: name, behind: behind, updated: ok, diverged: !ok))
        }
        return r
    }

    /// Integra lo que falta con avance rápido. Solo se llama cuando `ProjectProtocol.decide` dijo `.pull`.
    nonisolated static func fastForward(_ report: RepoReport, explicit: Bool = false) -> RepoReport {
        var r = report
        guard ProjectProtocol.decide(r, explicit: explicit) == .pull, let b = r.branch else { return r }
        var upstream = run(r.folder, ["rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{u}"])
        if upstream.status != 0 { upstream = Result(status: 0, out: "origin/\(b)") }
        let m = run(r.folder, ["merge", "--ff-only", upstream.out], timeout: 60)
        if m.status == 0 { r.pulled = r.behind; r.behind = 0 } else { r.pullFailed = true }
        return r
    }
}
