import Foundation
import JarvisCore

/// Autoprueba de la escritura: se activa SOLO con la variable de entorno JARVIS_SELFTEST=1.
/// Crea, edita, completa y deshace una tarea "ZZ autotest" en la lista de prueba y comprueba que
/// la pantalla (TaskStore) reacciona como debe, incluido revertir un cambio rechazado.
/// No cambia el uso normal de la app.
@MainActor
enum SelfTest {
    static func waitIdle(_ s: TaskStore) async {
        for _ in 0..<1500 {
            if !s.writing && s.message != nil { return }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
    }

    static func step(_ name: String, _ s: TaskStore, _ f: () -> Void) async {
        s.message = nil
        f()
        await waitIdle(s)
        print("\(name): \(s.messageIsError ? "ERROR" : "ok") - \(s.message ?? "(sin mensaje)")")
    }

    static func run() async {
        TaskStore.reconcileAfterWrite = false
        let s = TaskStore()
        s.load()
        guard s.writable.contains(where: ListChoice.isTestList) else {
            print("MAL: la lista de pruebas «Jarvis-pruebas» no está habilitada en writable_lists.txt")
            return
        }

        let locked = s.tasks.filter { !s.isWritable($0) }
        print("leidas: \(s.tasks.count) | editables: \(s.tasks.filter { s.isWritable($0) }.count) | con candado: \(locked.count) (listas: \(Set(locked.map { $0.list }).sorted()))")
        print("notas con salto raro: \(s.tasks.filter { ($0.notes ?? "").contains("⏎") }.count) | tareas sin identificador: \(s.tasks.filter { $0.rid.isEmpty }.count)")

        let idsAntes = Set(s.tasks.map { $0.rid })
        await step("crear", s) {
            s.perform([
                "action": "create", "list": "Jarvis-pruebas", "title": "ZZ autotest",
                "due": "2026-11-16 08:00", "priority": "media", "notes": "autotest",
            ], success: "creada")
        }
        guard let c = s.tasks.first(where: { !idsAntes.contains($0.rid) && $0.title == "ZZ autotest" }) else {
            print("MAL: la tarea creada no aparece en pantalla")
            return
        }
        print("aparece al instante: true | prioridad=\(c.priority) | lista=\(c.list) | id valido=\(c.rid.hasPrefix("x-apple-reminder://")) | editable=\(s.isWritable(c))")

        print("ultima tarea tratada registrada tras crear: \(s.lastTouchedRid == c.rid) | hace pocos segundos: \(s.lastTouchedAt.map { Date().timeIntervalSince($0) < 120 } ?? false)")

        // 1. Edición optimista: la fila cambia ANTES de que termine la escritura.
        s.message = nil
        s.edit(c, command: ["action": "update", "id": c.rid, "title": "ZZ autotest editado", "priority": "alta"])
        let alInstante = s.tasks.first { $0.rid == c.rid }
        print("editar - al instante: titulo=\(alInstante?.title ?? "-") prio=\(alInstante?.priority ?? "-") | guardando=\(s.writing)")
        await waitIdle(s)
        let trasEditar = s.tasks.first { $0.rid == c.rid }
        print("editar - terminado: \(s.messageIsError ? "ERROR" : "ok") - \(s.message ?? "-") | titulo=\(trasEditar?.title ?? "-") prio=\(trasEditar?.priority ?? "-")")

        // 2. Cambio rechazado (quitar fecha no está permitido): debe revertir lo mostrado.
        s.message = nil
        s.edit(trasEditar ?? c, command: ["action": "update", "id": c.rid, "title": "ESTE NO DEBE QUEDAR", "due": ""])
        let optimista = s.tasks.first { $0.rid == c.rid }
        print("rechazo - al instante en pantalla: titulo=\(optimista?.title ?? "-")")
        await waitIdle(s)
        let revertida = s.tasks.first { $0.rid == c.rid }
        print("rechazo - tras el error: titulo=\(revertida?.title ?? "-") | conserva fecha=\(revertida?.due != nil) | aviso=\(s.messageIsError ? "ERROR" : "ok"): \(s.message ?? "-")")

        // 3. Completar: la fila desaparece al instante.
        s.message = nil
        s.complete(revertida ?? c)
        print("completar - desaparece al instante: \(!s.tasks.contains { $0.rid == c.rid })")
        await waitIdle(s)
        print("completar - terminado: \(s.messageIsError ? "ERROR" : "ok") - \(s.message ?? "-")")

        // 4. Deshacer tres veces: reabre, restaura la edición y borra lo creado.
        await step("deshacer 1 (reabre)", s) { s.undo() }
        print("  vuelve a aparecer: \(s.tasks.contains { $0.rid == c.rid }) | pendientes de deshacer: \(s.undoCount)")
        await step("deshacer 2 (edicion)", s) { s.undo() }
        let restaurada = s.tasks.first { $0.rid == c.rid }
        print("  titulo restaurado: \(restaurada?.title ?? "-") | prio=\(restaurada?.priority ?? "-") | pendientes: \(s.undoCount)")
        await step("deshacer 3 (borra lo creado)", s) { s.undo() }
        print("  ya no esta en pantalla: \(!s.tasks.contains { $0.rid == c.rid }) | pendientes: \(s.undoCount)")

        await step("deshacer sin nada pendiente", s) { s.undo() }
        await step("crear en lista no habilitada (debe rechazar)", s) {
            s.perform(["action": "create", "list": "Lista-no-habilitada", "title": "NO DEBE CREARSE"], success: "MAL: se creo")
        }

        await proposalFlow(s)
    }

    /// Flujo de propuestas con respuestas SIMULADAS del modelo: interpretar, confirmar y deshacer.
    static func proposalFlow(_ s: TaskStore) async {
        print("\n== Flujo de propuestas (respuestas simuladas, sin modelo) ==")
        // Estas propuestas se CONFIRMAN de verdad: solo pueden apuntar a la lista de pruebas, nunca a una real.
        let testWritable = s.writable.filter(ListChoice.isTestList)
        guard !testWritable.isEmpty else {
            print("MAL: no hay ninguna lista de pruebas habilitada (writable_lists.txt); no se prueba el flujo para no tocar listas reales")
            return
        }
        var numbered = s.tasks.filter { !$0.done }

        // 1. Crear (confirmar la tarjeta)
        let r1 = "{\"action\":\"create\",\"title\":\"ZZ por chat\",\"due\":\"2026-11-17 09:30\",\"priority\":\"alta\"}"
        guard case .proposal(let p1) = ActionParser.interpret(reply: r1, numbered: numbered, writable: testWritable) else {
            print("MAL: no salio una propuesta de crear")
            return
        }
        print("tarjeta: \(p1.headline) | \(p1.lines.joined(separator: " | "))")
        var res1: (Bool, String)?
        s.message = nil
        s.perform(p1.command, success: "Tarea creada", onDone: { res1 = ($0, $1) })
        await waitIdle(s)
        print("crear confirmado: \(res1?.0 ?? false) - \(res1?.1 ?? "sin respuesta")")

        numbered = s.tasks.filter { !$0.done }
        guard let idx = numbered.firstIndex(where: { $0.title == "ZZ por chat" }) else {
            print("MAL: la tarea creada no aparece")
            return
        }

        // 2. Editar por número, con la respuesta envuelta en texto y ```json (como a veces responden los modelos)
        let r2 = "Claro, aquí está:\n```json\n{\"action\":\"update\",\"task\":\(idx + 1),\"priority\":\"baja\",\"title\":\"ZZ por chat editada\"}\n```"
        if case .proposal(let p2) = ActionParser.interpret(reply: r2, numbered: numbered, writable: testWritable) {
            print("tarjeta: \(p2.headline) | \(p2.lines.joined(separator: " | "))")
            var res2: (Bool, String)?
            s.message = nil
            s.edit(numbered[idx], command: p2.command, onDone: { res2 = ($0, $1) })
            await waitIdle(s)
            let t = s.tasks.first { $0.rid == numbered[idx].rid }
            print("editar confirmado: \(res2?.0 ?? false) - \(res2?.1 ?? "sin respuesta") | pantalla: titulo=\(t?.title ?? "-") prio=\(t?.priority ?? "-")")
        } else {
            print("MAL: no salio propuesta de editar")
        }

        // 3. Completar
        numbered = s.tasks.filter { !$0.done }
        if let i2 = numbered.firstIndex(where: { $0.rid == numbered[idx].rid }),
           case .proposal(let p3) = ActionParser.interpret(reply: "{\"action\":\"complete\",\"task\":\(i2 + 1)}", numbered: numbered, writable: testWritable) {
            var res3: (Bool, String)?
            s.message = nil
            s.complete(numbered[i2], onDone: { res3 = ($0, $1) })
            await waitIdle(s)
            print("tarjeta: \(p3.headline) | completar confirmado: \(res3?.0 ?? false)")
        } else {
            print("MAL: no salio propuesta de completar")
        }

        // 4. Casos que NO deben generar tarjeta
        if let locked = numbered.firstIndex(where: { !s.isWritable($0) }) {
            let o = ActionParser.interpret(reply: "{\"action\":\"complete\",\"task\":\(locked + 1)}", numbered: numbered, writable: testWritable)
            if case .text(let t) = o { print("tarea de solo lectura: rechazada sin tarjeta = \(t.contains("solo de lectura"))") } else { print("MAL: salio tarjeta para una tarea de solo lectura") }
        }
        let bad: [(String, String)] = [
            ("numero inexistente", "{\"action\":\"complete\",\"task\":999}"),
            ("sin numero", "{\"action\":\"complete\"}"),
            ("accion rara (borrar)", "{\"action\":\"delete\",\"task\":1}"),
            ("texto sin JSON", "Claro, con gusto te ayudo."),
            ("crear sin titulo", "{\"action\":\"create\"}"),
            ("fecha invalida se ignora", "{\"action\":\"create\",\"title\":\"x\",\"due\":\"manana\"}"),
        ]
        for (label, reply) in bad {
            let o = ActionParser.interpret(reply: reply, numbered: numbered, writable: testWritable)
            switch o {
            case .text: print("  \(label): sin tarjeta (correcto)")
            case .proposal(let p): print("  \(label): \(p.due == nil && p.kind == .create ? "tarjeta de crear sin fecha (correcto)" : "MAL: salio tarjeta")")
            }
        }

        // 5. Limpieza: deshacer lo hecho en este tramo (crear, editar, completar)
        for n in 1...3 {
            await step("limpieza \(n)", s) { s.undo() }
        }
        print("ya no esta la tarea de prueba en pantalla: \(!s.tasks.contains { $0.title.hasPrefix("ZZ por chat") })")
    }
}
