import Foundation
import SwiftUI

// MARK: - Configuración

enum Config {
    static let projectDir = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Projects/openjarvis-local")
    static var vaultFile: URL { projectDir.appendingPathComponent("vault/recordatorios.md") }
    static var exportScript: URL { projectDir.appendingPathComponent("export_reminders.sh") }
    static var startScript: URL { projectDir.appendingPathComponent("start_jarvis.sh") }
    static let baseURL = URL(string: "http://127.0.0.1:8000")!

    /// La clave se lee de .env cada vez que se necesita. No se guarda dentro de la app.
    static func apiKey() -> String {
        let env = projectDir.appendingPathComponent(".env")
        guard let text = try? String(contentsOf: env, encoding: .utf8) else { return "" }
        let prefix = "OPENJARVIS_API_KEY="
        for line in text.split(separator: "\n") where line.hasPrefix(prefix) {
            return String(line.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
        }
        return ""
    }
}

// MARK: - Tareas

struct TaskItem: Identifiable, Hashable {
    let uid = UUID()
    var title: String
    var due: Date?
    var high: Bool
    var notes: String?
    var done: Bool
    var list: String = ""
    var rid: String = ""          // identificador único de Recordatorios
    var priority: String = "ninguna"   // ninguna | baja | media | alta

    /// Estable entre refrescos cuando hay identificador, para que la lista no parpadee.
    var id: String { rid.isEmpty ? uid.uuidString : rid }
}

enum TaskParser {
    static func parse(_ text: String) -> [TaskItem] {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd HH:mm"

        var out: [TaskItem] = []
        var currentList = ""
        for raw in text.split(separator: "\n", omittingEmptySubsequences: true) {
            var line = String(raw)
            if line.hasPrefix("## Lista: ") {
                currentList = String(line.dropFirst(10))
                continue
            }
            let done: Bool
            if line.hasPrefix("- [ ] ") {
                done = false
            } else if line.hasPrefix("- [x] ") {
                done = true
            } else {
                continue
            }
            line = String(line.dropFirst(6))

            // Identificador al final de la línea: [id:x-apple-reminder://...]
            var rid = ""
            if line.hasSuffix("]"), let r = line.range(of: " [id:", options: .backwards) {
                rid = String(line[r.upperBound..<line.index(before: line.endIndex)])
                line = String(line[..<r.lowerBound])
            }

            var notes: String? = nil
            if let r = line.range(of: " - notas: ") {
                let rawNotes = String(line[r.upperBound...])
                let cleaned = rawNotes.components(separatedBy: "⏎")
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
                    .joined(separator: " · ")
                notes = cleaned.isEmpty ? nil : cleaned
                line = String(line[..<r.lowerBound])
            }

            var priority = "ninguna"
            for name in ["alta", "media", "baja"] {
                if let r = line.range(of: " (prioridad: \(name))") {
                    priority = name
                    line.removeSubrange(r)
                }
            }

            var due: Date? = nil
            if let r = line.range(of: " (vence: "),
               let end = line.range(of: ")", range: r.upperBound..<line.endIndex) {
                let s = String(line[r.upperBound..<end.lowerBound])
                due = fmt.date(from: s)
                line.removeSubrange(r.lowerBound..<end.upperBound)
            }

            out.append(TaskItem(
                title: line.trimmingCharacters(in: .whitespaces),
                due: due, high: priority == "alta", notes: notes, done: done,
                list: currentList, rid: rid, priority: priority
            ))
        }
        return out
    }
}

// MARK: - Escritura en Recordatorios (a través de reminders_write.py)

struct WriteResult {
    var ok: Bool
    var error: String?
    var warning: String?
    var raw: [String: Any]
}

enum Writer {
    static var script: URL { Config.projectDir.appendingPathComponent("reminders_write.py") }
    static var writableFile: URL { Config.projectDir.appendingPathComponent("writable_lists.txt") }

    /// Listas donde se permite escribir (la barandilla real vive en el script; esto solo adapta la pantalla).
    static func writableLists() -> Set<String> {
        guard let text = try? String(contentsOf: writableFile, encoding: .utf8) else { return [] }
        return Set(
            text.split(separator: "\n")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
        )
    }

    static func parseDue(_ s: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.date(from: s)
    }

    static func dueString(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.string(from: d)
    }

    nonisolated static func run(_ command: [String: Any]) async -> WriteResult {
        await withCheckedContinuation { (cont: CheckedContinuation<WriteResult, Never>) in
            DispatchQueue.global().async {
                let failure = { (msg: String) in
                    cont.resume(returning: WriteResult(ok: false, error: msg, warning: nil, raw: [:]))
                }
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/usr/bin/env")
                p.arguments = ["python3", Writer.script.path]
                var env = ProcessInfo.processInfo.environment
                env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:" + (env["PATH"] ?? "")
                p.environment = env
                let inPipe = Pipe()
                let outPipe = Pipe()
                p.standardInput = inPipe
                p.standardOutput = outPipe
                p.standardError = Pipe()
                do {
                    try p.run()
                } catch {
                    failure("No pude ejecutar el escritor de Recordatorios.")
                    return
                }
                if let data = try? JSONSerialization.data(withJSONObject: command) {
                    inPipe.fileHandleForWriting.write(data)
                }
                inPipe.fileHandleForWriting.closeFile()
                let out = outPipe.fileHandleForReading.readDataToEndOfFile()
                p.waitUntilExit()
                guard let obj = try? JSONSerialization.jsonObject(with: out) as? [String: Any] else {
                    failure("Respuesta inesperada del escritor de Recordatorios.")
                    return
                }
                cont.resume(returning: WriteResult(
                    ok: (obj["ok"] as? Bool) ?? false,
                    error: obj["error"] as? String,
                    warning: obj["warning"] as? String,
                    raw: obj
                ))
            }
        }
    }
}

@MainActor
final class TaskStore: ObservableObject {
    @Published var tasks: [TaskItem] = []
    @Published var loading = false
    @Published var lastUpdated: Date?
    @Published var error: String?
    @Published var writing = false
    @Published var message: String?
    @Published var messageIsError = false
    @Published var undoCount = 0
    /// Última tarea creada o cambiada: a ella se refieren las correcciones sin nombre ("márcalo como urgente").
    var lastTouchedRid: String?
    var lastTouchedAt: Date?
    static var reconcileAfterWrite = true   // solo se apaga en la autoprueba
    /// Marca de inicio de sesión, con el mismo formato que el registro de cambios (hora local ISO).
    private let sessionStart: String = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSSSS"
        return f.string(from: Date())
    }()
    private(set) var writable: Set<String> = Writer.writableLists()
    private var timer: Timer?
    private var messageToken = 0

    func isWritable(_ t: TaskItem) -> Bool { !t.rid.isEmpty && writable.contains(t.list) }

    /// Relee los Recordatorios cada 5 minutos mientras la app está abierta.
    func startAutoRefresh() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    func load() {
        writable = Writer.writableLists()
        if let text = try? String(contentsOf: Config.vaultFile, encoding: .utf8) {
            tasks = TaskParser.parse(text)
            let attrs = try? FileManager.default.attributesOfItem(atPath: Config.vaultFile.path)
            lastUpdated = attrs?[.modificationDate] as? Date
        }
    }

    func refresh() {
        guard !loading else { return }
        loading = true
        error = nil
        Task {
            let failure = await Self.runExport()
            self.load()
            self.error = failure
            self.loading = false
        }
    }

    // MARK: Cambios

    func flash(_ text: String, error: Bool) {
        message = text
        messageIsError = error
        messageToken += 1
        let token = messageToken
        Task {
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            if token == self.messageToken { self.message = nil }
        }
    }

    /// Completa una tarea: la fila desaparece al instante y vuelve si el cambio falla.
    func complete(_ t: TaskItem, onDone: ((Bool, String) -> Void)? = nil) {
        guard !writing else {
            onDone?(false, "Hay otro cambio en curso; inténtalo de nuevo en unos segundos.")
            return
        }
        let backup = tasks
        tasks.removeAll { $0.rid == t.rid }
        perform(["action": "complete", "id": t.rid], success: "Completada: \(t.title)",
                onFailure: { self.tasks = backup }, onDone: onDone)
    }

    /// Edita una tarea: la fila cambia al instante y vuelve a como estaba si el cambio falla.
    func edit(_ t: TaskItem, command: [String: Any], onDone: ((Bool, String) -> Void)? = nil) {
        guard !writing else {
            onDone?(false, "Hay otro cambio en curso; inténtalo de nuevo en unos segundos.")
            return
        }
        let backup = tasks
        if let i = tasks.firstIndex(where: { $0.rid == t.rid }) {
            var n = tasks[i]
            if let v = command["title"] as? String { n.title = v }
            if let v = command["due"] as? String { n.due = Writer.parseDue(v) }
            if let v = command["priority"] as? String { n.priority = v; n.high = v == "alta" }
            if let v = command["notes"] as? String { n.notes = v.isEmpty ? nil : v }
            tasks[i] = n
        }
        perform(command, success: "Tarea actualizada", onFailure: { self.tasks = backup }, onDone: onDone)
    }

    func perform(_ command: [String: Any], success: String,
                 onFailure: (() -> Void)? = nil, onDone: ((Bool, String) -> Void)? = nil) {
        guard !writing else {
            onDone?(false, "Hay otro cambio en curso; inténtalo de nuevo en unos segundos.")
            return
        }
        writing = true
        let action = command["action"] as? String ?? ""
        Task {
            let r = await Writer.run(command)
            self.writing = false
            if r.ok {
                self.undoCount = action == "undo" ? max(0, self.undoCount - 1) : self.undoCount + 1
                self.applyLocally(action: action, result: r)
                if action != "undo", let s = r.raw["state"] as? [String: Any], let id = s["id"] as? String {
                    self.lastTouchedRid = id
                    self.lastTouchedAt = Date()
                }
                self.flash(r.warning ?? success, error: false)
                onDone?(true, r.warning ?? success)
            } else {
                onFailure?()
                if (r.error ?? "").contains("No hay cambios para deshacer") { self.undoCount = 0 }
                self.flash(r.error ?? "No se pudo aplicar el cambio.", error: true)
                onDone?(false, r.error ?? "No se pudo aplicar el cambio.")
            }
            // Reconcilia con Recordatorios (espera si ya hay una lectura en curso).
            if TaskStore.reconcileAfterWrite {
                while self.loading { try? await Task.sleep(nanoseconds: 500_000_000) }
                self.refresh()
            }
        }
    }

    /// Solo se deshacen cambios hechos en ESTA sesión: nunca algo de una sesión anterior.
    func undo() {
        perform(["action": "undo", "since": sessionStart], success: "Cambio deshecho")
    }

    /// Actualiza la pantalla al instante, sin esperar a la relectura completa.
    private func applyLocally(action: String, result: WriteResult) {
        // Deshacer una creación: la tarea se borró, hay que quitarla de la pantalla.
        if action == "undo", (result.raw["undid"] as? String) == "create",
           let removedId = result.raw["id"] as? String {
            tasks.removeAll { $0.rid == removedId }
            return
        }
        guard let s = result.raw["state"] as? [String: Any], let rid = s["id"] as? String else {
            return
        }
        let completed = (s["completed"] as? Bool) ?? false
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd HH:mm"
        let dueText = (s["due"] as? String) ?? ""
        let notes = (s["notes"] as? String) ?? ""
        let priority = (s["priority"] as? String) ?? "ninguna"
        let item = TaskItem(
            title: (s["title"] as? String) ?? "",
            due: dueText.isEmpty ? nil : fmt.date(from: dueText),
            high: priority == "alta",
            notes: notes.isEmpty ? nil : notes.replacingOccurrences(of: "\n", with: " · "),
            done: completed,
            list: (s["list"] as? String) ?? "",
            rid: rid,
            priority: priority
        )
        if let i = tasks.firstIndex(where: { $0.rid == rid }) {
            if completed { tasks.remove(at: i) } else { tasks[i] = item }
        } else if !completed {
            tasks.append(item)
        }
    }

    nonisolated static func runExport() async -> String? {
        await withCheckedContinuation { (cont: CheckedContinuation<String?, Never>) in
            DispatchQueue.global().async {
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/bin/bash")
                p.arguments = [Config.exportScript.path]
                let errPipe = Pipe()
                p.standardError = errPipe
                p.standardOutput = Pipe()
                do {
                    try p.run()
                } catch {
                    cont.resume(returning: "No pude ejecutar la exportación.")
                    return
                }
                p.waitUntilExit()
                if p.terminationStatus == 0 {
                    cont.resume(returning: nil)
                } else {
                    let data = errPipe.fileHandleForReading.readDataToEndOfFile()
                    let msg = String(data: data, encoding: .utf8) ?? ""
                    cont.resume(returning: msg.isEmpty ? "No pude leer Recordatorios." : String(msg.prefix(160)))
                }
            }
        }
    }
}

// MARK: - Chat y estado de Jarvis

struct ChatMessage: Identifiable, Hashable {
    enum Role { case user, assistant }
    let id = UUID()
    let role: Role
    let text: String
    var proposal: Proposal? = nil   // si no es nil, se muestra como tarjeta de confirmación
}

struct JarvisError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

@MainActor
final class JarvisClient: ObservableObject {
    @Published var online = false
    @Published var model = ""
    @Published var thinking = false
    @Published var starting = false
    var modelOverride: String?   // solo para pruebas comparativas de modelos
    private var timer: Timer?

    func startPolling() {
        Task { await checkStatus() }
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.checkStatus() }
        }
    }

    func checkStatus() async {
        var req = URLRequest(url: Config.baseURL.appendingPathComponent("health"))
        req.timeoutInterval = 2
        var ok = false
        if let (_, resp) = try? await URLSession.shared.data(for: req),
           (resp as? HTTPURLResponse)?.statusCode == 200 {
            ok = true
        }
        online = ok
        if ok {
            if model.isEmpty { await loadModel() }
        } else {
            model = ""
        }
    }

    private func authorized(_ url: URL, timeout: TimeInterval) -> URLRequest {
        var req = URLRequest(url: url)
        req.setValue("Bearer \(Config.apiKey())", forHTTPHeaderField: "Authorization")
        req.timeoutInterval = timeout
        return req
    }

    func loadModel() async {
        let req = authorized(Config.baseURL.appendingPathComponent("v1/info"), timeout: 3)
        if let (data, _) = try? await URLSession.shared.data(for: req),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let m = obj["model"] as? String {
            model = m
        }
    }

    /// Enciende Ollama, Docker y Jarvis usando start_jarvis.sh (sin abrir el navegador).
    func start() {
        guard !starting else { return }
        starting = true
        Task.detached {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/bash")
            p.arguments = [Config.startScript.path, "--no-open"]
            p.standardOutput = Pipe()
            p.standardError = Pipe()
            try? p.run()
            p.waitUntilExit()
            await MainActor.run { self.starting = false }
            await self.checkStatus()
        }
    }

    /// Al abrir la app: si Jarvis no responde, lo enciende solo.
    func autoStartIfNeeded() async {
        await checkStatus()
        if !online && !starting { start() }
    }

    /// Habla DIRECTO con Ollama, sin el agente del servidor (que a veces entra en un bucle de
    /// herramientas y termina con "Maximum turns reached"). `json` fuerza una salida JSON válida.
    func ollamaChat(system: String?, messages: [[String: String]], json: Bool) async throws -> String {
        var req = URLRequest(url: URL(string: "http://127.0.0.1:11434/api/chat")!)
        req.httpMethod = "POST"
        req.timeoutInterval = 180
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var msgs = messages
        if let system { msgs.insert(["role": "system", "content": system], at: 0) }
        var body: [String: Any] = [
            "model": modelOverride ?? (model.isEmpty ? "qwen3.5:4b" : model),
            "messages": msgs,
            "stream": false,
            "think": false,
            // La charla se queda corta (se dice en voz alta); las órdenes en JSON necesitan más espacio.
            "options": ["temperature": json ? 0.0 : 0.4, "num_predict": json ? 400 : 220],
            // Mantiene el modelo despierto: evita la espera de volver a cargarlo.
            "keep_alive": "30m",
        ]
        if json { body["format"] = "json" }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let started = Date()
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else {
            throw JarvisError(message: "El modelo respondió con un error.")
        }
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let msg = obj["message"] as? [String: Any],
              let text = msg["content"] as? String else {
            throw JarvisError(message: "No entendí la respuesta del modelo.")
        }
        // Solo tiempos y tamaños, nunca el contenido de lo que hablas.
        let load = ((obj["load_duration"] as? Double) ?? 0) / 1e9
        Perf.log("modelo", started, "carga=\(String(format: "%.1f", load))s entrada=\(obj["prompt_eval_count"] ?? 0) salida=\(obj["eval_count"] ?? 0) json=\(json)")
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Charla con el modelo. Va directo a Ollama; si falla (y no es modo orden), usa el servidor.
    func chat(_ prompt: String, history: [ChatMessage], system: String? = nil, json: Bool = false) async throws -> String {
        thinking = true
        defer { thinking = false }
        var messages: [[String: String]] = []
        for m in history.suffix(10) {
            messages.append(["role": m.role == .user ? "user" : "assistant", "content": m.text])
        }
        do {
            return try await ollamaChat(system: system, messages: messages, json: json)
        } catch {
            if json { throw error }   // en modo orden no hay plan B: mejor un error claro
            return try await chatViaServer(prompt, history: history, system: system)
        }
    }

    /// Plan B para la charla libre: pasa por el servidor de OpenJarvis.
    func chatViaServer(_ prompt: String, history: [ChatMessage], system: String? = nil) async throws -> String {
        thinking = true
        defer { thinking = false }

        var req = authorized(Config.baseURL.appendingPathComponent("v1/chat/completions"), timeout: 180)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")

        var messages: [[String: String]] = []
        if let system { messages.append(["role": "system", "content": system]) }
        for m in history.suffix(10) {
            messages.append(["role": m.role == .user ? "user" : "assistant", "content": m.text])
        }
        let body: [String: Any] = [
            "model": modelOverride ?? (model.isEmpty ? "qwen3.5:4b" : model),
            "messages": messages,
            "max_tokens": 800,
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else {
            throw JarvisError(message: "Jarvis respondió con un error.")
        }
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = obj["choices"] as? [[String: Any]],
              let msg = choices.first?["message"] as? [String: Any],
              let text = msg["content"] as? String else {
            throw JarvisError(message: "No entendí la respuesta de Jarvis.")
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Pregunta sobre tus datos (Deep Research): lee la base de conocimiento.
    func research(_ query: String) async throws -> String {
        thinking = true
        defer { thinking = false }

        var req = authorized(Config.baseURL.appendingPathComponent("api/research"), timeout: 180)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = ["query": query, "model": model.isEmpty ? "qwen3.5:4b" : model]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, resp) = try await URLSession.shared.bytes(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else {
            throw JarvisError(message: "Jarvis respondió con un error.")
        }
        var text = ""
        for try await line in bytes.lines {
            guard line.hasPrefix("data: ") else { continue }
            let json = String(line.dropFirst(6))
            if let d = json.data(using: .utf8),
               let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
               (o["type"] as? String) == "synthesis",
               let t = o["text"] as? String {
                text += t
            }
        }
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.isEmpty ? "No encontré una respuesta en tus datos." : clean
    }
}
