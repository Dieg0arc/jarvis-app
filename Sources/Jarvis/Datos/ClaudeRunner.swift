import Foundation
import JarvisCore

/// Corre Claude Code (`claude -p`) en segundo plano para un proyecto, lee su respuesta y se la entrega a Jarvis.
///
/// Seguridad: sin shell (la instrucción es UN argumento), con la entrada vacía (no se queda esperando), solo en carpetas
/// del proyecto que existen dentro de tu carpeta personal, con las herramientas permitidas y bloqueadas de `ClaudeCode`
/// (editar sí; borrar, commit y push no), con tope de gasto y de tiempo. Si pides parar, se detiene.
@MainActor
final class ClaudeRunner {
    static let shared = ClaudeRunner()

    /// Un encargo en marcha. Se lee desde otro hilo para esperar la respuesta, por eso es `@unchecked Sendable`.
    private final class Job: @unchecked Sendable {
        let process = Process()
        let pipe = Pipe()
        let started = Date()
        var stopped = false
    }

    private var jobs: [String: Job] = [:]
    /// El proyecto cuya respuesta de Claude está esperando tu «sí», «no» o «haz esto» (y desde cuándo).
    var awaitingReply: String?
    var awaitingSince: Date?
    /// La última vez a Claude se le negaron comandos (solo sirve para contestar «sí, autorizo» con una explicación; ya no habilita nada).
    var lastDenied = false

    /// Carpetas del proyecto con cambios sin guardar en git (`git status --porcelain` con algo escrito). Una carpeta que no es
    /// un repositorio no cuenta (git contesta 128); si git no se puede ejecutar o tarda más de 10 s, se considera sucia (falla cerrado).
    nonisolated static func dirtyFolders(_ folders: [String]) -> [String] {
        folders.filter { folder in
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/git")
            p.arguments = ["-C", folder, "status", "--porcelain"]
            p.standardInput = FileHandle.nullDevice
            p.standardError = FileHandle.nullDevice
            let pipe = Pipe()
            p.standardOutput = pipe
            do { try p.run() } catch { return true }
            let killer = DispatchWorkItem { if p.isRunning { p.terminate() } }
            DispatchQueue.global().asyncAfter(deadline: .now() + 10, execute: killer)
            let data = (try? pipe.fileHandleForReading.readToEnd()) ?? Data()
            p.waitUntilExit()
            killer.cancel()
            if p.terminationReason == .uncaughtSignal { return true }       // se cortó por tiempo
            if p.terminationStatus == 128 { return false }                    // no es un repositorio
            if p.terminationStatus != 0 { return true }
            return ClaudeCode.hasUncommittedChanges(porcelain: String(decoding: data, as: UTF8.self))
        }
    }

    static let timeout: TimeInterval = 25 * 60
    private static let candidates = [".local/bin/claude", ".npm-global/bin/claude"]

    static var binary: URL? {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let paths = candidates.map { home.appendingPathComponent($0).path } + ["/opt/homebrew/bin/claude", "/usr/local/bin/claude"]
        return paths.first { FileManager.default.isExecutableFile(atPath: $0) }.map { URL(fileURLWithPath: $0) }
    }

    func isRunning(_ project: String) -> Bool { jobs[project] != nil }
    var runningNames: [String] { jobs.keys.sorted() }
    func minutes(_ project: String) -> Int { jobs[project].map { max(1, Int(Date().timeIntervalSince($0.started) / 60)) } ?? 0 }

    // MARK: Conversación de cada proyecto (se retoma si es de hace menos de 3 h)

    private func sessionKey(_ project: String) -> String { "claudeSession.\(project)" }

    func savedSession(_ project: String) -> String? {
        guard let raw = UserDefaults.standard.string(forKey: sessionKey(project)) else { return nil }
        let parts = raw.split(separator: "|").map(String.init)
        guard parts.count == 2, let at = TimeInterval(parts[1]), ClaudeCode.isValidSession(parts[0]),
              Date().timeIntervalSince1970 - at < ClaudeCode.sessionLifetime else { return nil }
        return parts[0]
    }

    private func save(session: String, project: String) {
        UserDefaults.standard.set("\(session)|\(Int(Date().timeIntervalSince1970))", forKey: sessionKey(project))
    }

    // MARK: Correr y parar

    enum Start { case started, alreadyRunning, notInstalled, noFolder, failed }

    /// Lanza el encargo y vuelve ya; cuando Claude termina llama `done` (resultado, y si fue porque lo detuviste).
    func start(project: Proyecto, prompt: String, grants: [String] = [], onEvent: @escaping @MainActor (ClaudeCode.StreamEvent) -> Void = { _ in },
               done: @escaping @MainActor (ClaudeCode.Result?, Bool) -> Void) -> Start {
        guard jobs[project.nombre] == nil else { return .alreadyRunning }
        guard let folders = ProjectLauncher.claudeFolders(of: project) else { return .noFolder }
        // En las pruebas (JARVIS_SIN_ABRIR) no corre Claude de verdad, salvo que se pida con JARVIS_CLAUDE_REAL=1.
        if ProjectLauncher.simulated && ProcessInfo.processInfo.environment["JARVIS_CLAUDE_REAL"] == nil {
            RoutineConfig.abiertoEnPruebas.append("claude:\(project.nombre):\(prompt)" + (grants.isEmpty ? "" : "|autorizados:\(grants.joined(separator: ";"))"))
            // JARVIS_CLAUDE_NIEGA="npm run dev": simula que a Claude se le negó ese comando (para probar la autorización).
            let negado = ProcessInfo.processInfo.environment["JARVIS_CLAUDE_NIEGA"].flatMap { grants.isEmpty ? $0 : nil }
            onEvent(.tool("lee package.json"))
            onEvent(.text("(simulado) Estoy revisando el módulo."))
            let simulated = ClaudeCode.Result(text: "(simulado) Claude revisó el módulo y todo está bien.", denied: negado == nil ? [] : ["Bash"],
                                              deniedCommands: negado.map { [$0] } ?? [])
            onEvent(.result(simulated))
            done(simulated, false)
            return .started
        }
        guard let binary = Self.binary else { return .notInstalled }

        let job = Job()
        let p = job.process
        p.executableURL = binary
        p.arguments = ClaudeCode.arguments(prompt: prompt, resume: savedSession(project.nombre), extraFolders: folders.extra, grants: grants)
        p.currentDirectoryURL = URL(fileURLWithPath: folders.work)
        var env = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        env["PATH"] = ["\(home)/.local/bin", "\(home)/.npm-global/bin", "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin"]
            .joined(separator: ":")
        p.environment = env
        p.standardInput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        p.standardOutput = job.pipe
        do { try p.run() } catch { return .failed }
        jobs[project.nombre] = job

        let name = project.nombre
        Task.detached { [job] in
            // Lee lo que Claude va haciendo, línea por línea, y se lo muestra a Diego en vivo (chat y pestaña de Warp).
            let handle = job.pipe.fileHandleForReading
            var buffer = Data()
            var final: ClaudeCode.Result?
            func emit(line: Data) async {
                for e in ClaudeCode.parseStreamLine(String(decoding: line, as: UTF8.self)) {
                    if case .result(let r) = e { final = r }
                    await MainActor.run { onEvent(e) }
                }
            }
            while true {
                let chunk = handle.availableData
                if chunk.isEmpty { break }
                buffer.append(chunk)
                while let nl = buffer.firstIndex(of: 0x0A) {
                    let line = Data(buffer[buffer.startIndex..<nl])
                    buffer.removeSubrange(buffer.startIndex...nl)
                    await emit(line: line)
                }
            }
            if !buffer.isEmpty { await emit(line: buffer) }
            job.process.waitUntilExit()
            let result = final
            await MainActor.run {
                let runner = ClaudeRunner.shared
                if runner.jobs[name] === job { runner.jobs[name] = nil }
                if let session = result?.session { runner.save(session: session, project: name) }
                done(result, job.stopped)
            }
        }
        Task.detached { [job] in
            try? await Task.sleep(nanoseconds: UInt64(Self.timeout * 1_000_000_000))
            if job.process.isRunning { job.process.terminate() }
        }
        return .started
    }

    /// Detiene lo que Claude esté haciendo. Devuelve los proyectos que detuvo.
    func stopAll() -> [String] {
        let names = runningNames
        for n in names {
            jobs[n]?.stopped = true
            jobs[n]?.process.terminate()
        }
        return names
    }
}
