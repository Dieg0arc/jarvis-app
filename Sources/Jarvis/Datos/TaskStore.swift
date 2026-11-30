import Foundation
import SwiftUI
import JarvisCore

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
    /// La libreta (solo para saber qué recordatorios son suscripciones y esconderlos de las tareas).
    var life: LifeBook?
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
            // Tus suscripciones y la tarjeta de crédito son cobros (los cuidan la libreta y Gastos), no tareas: no entran en la lista ni en el resumen.
            tasks = TaskParser.parse(text).filter { life?.isSubscription(title: $0.title) != true && !LifeBook.isCardCharge(title: $0.title) }
            let attrs = try? FileManager.default.attributesOfItem(atPath: Config.vaultFile.path)
            lastUpdated = attrs?[.modificationDate] as? Date
        }
    }

    func refresh() {
        guard !loading else { return }
        loading = true
        error = nil
        let started = Date()
        Task {
            let failure = await Self.runExport()
            Perf.log("lectura-recordatorios", started, failure == nil ? "ok" : "con-error")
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
            if let v = command["due"] as? String { n.due = DueFormat.parse(v) }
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
                p.standardOutput = FileHandle.nullDevice
                do {
                    try p.run()
                } catch {
                    cont.resume(returning: "No pude ejecutar la exportación.")
                    return
                }
                // Si Recordatorios no responde, la lectura no puede quedarse «cargando» para siempre:
                // mientras `loading` siga encendido no se vuelve a leer nada.
                let timedOut = TimeoutFlag()
                let killer = DispatchWorkItem { if p.isRunning { timedOut.set(); p.terminate() } }
                DispatchQueue.global().asyncAfter(deadline: .now() + 90, execute: killer)
                // Se lee ANTES de esperar: así un mensaje largo no puede dejar el proceso bloqueado.
                let data = errPipe.fileHandleForReading.readDataToEndOfFile()
                p.waitUntilExit()
                killer.cancel()
                if timedOut.isSet {
                    cont.resume(returning: "Recordatorios no respondió a tiempo. Se mostrarán las tareas de la última lectura.")
                } else if p.terminationStatus == 0 {
                    cont.resume(returning: nil)
                } else {
                    let msg = String(data: data, encoding: .utf8) ?? ""
                    cont.resume(returning: msg.isEmpty ? "No pude leer Recordatorios." : String(msg.prefix(160)))
                }
            }
        }
    }
}
