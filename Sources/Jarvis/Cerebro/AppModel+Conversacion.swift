import Foundation
import JarvisCore

extension AppModel {
    /// Aplica la propuesta SOLO cuando el usuario pulsa Confirmar.
    func confirm(_ m: ChatMessage) {
        guard let i = chat.firstIndex(where: { $0.id == m.id }),
              let p = chat[i].proposal, p.status == .pending else { return }
        chat[i].proposal?.status = .working
        let id = m.id
        let finish: (Bool, String) -> Void = { [weak self] ok, text in
            guard let self, let j = self.chat.firstIndex(where: { $0.id == id }) else { return }
            self.chat[j].proposal?.status = ok ? .done(text) : .failed(text)
        }
        let gone = "Esa tarea ya no está en la lista. Actualiza e inténtalo de nuevo."
        switch p.kind {
        case .create:
            tasks.perform(p.command, success: "Tarea creada", onDone: finish)
        case .complete:
            if let t = tasks.tasks.first(where: { $0.rid == p.rid }) {
                tasks.complete(t, onDone: finish)
            } else { finish(false, gone) }
        case .update:
            if let t = tasks.tasks.first(where: { $0.rid == p.rid }) {
                tasks.edit(t, command: p.command, onDone: finish)
            } else { finish(false, gone) }
        }
    }

    func cancel(_ m: ChatMessage) {
        guard let i = chat.firstIndex(where: { $0.id == m.id }),
              chat[i].proposal?.status == .pending else { return }
        chat[i].proposal?.status = .cancelled
    }

    func send() { sendMessage(byVoice: false) }

    func sendMessage(byVoice: Bool) {
        let q = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        // La rutina de la mañana no usa el modelo (responde con frases guardadas), así que va antes de las demás comprobaciones.
        if routineHandles(q) { input = ""; return }
        // Preguntas directas sobre tu día (qué hora es, tu tarea más urgente, tus eventos…): las contesta el código con
        // tus datos reales, al instante y sin inventar nada. No necesitan el modelo.
        let nowQ = Clock.now
        let slotsQ = calendar.access == .granted ? FreeSlots.compute(events: calendar.events, day: nowQ, now: nowQ) : []
        if let a = QuickAnswers.answer(q, now: nowQ, tasks: tasks.tasks, events: calendar.events,
                                       calendar: calendar.access, slots: slotsQ) {
            voice.replyByVoice = byVoice
            input = ""
            chat.append(ChatMessage(role: .user, text: q))
            chat.append(ChatMessage(role: .assistant, text: a))
            return
        }
        guard jarvis.online, !jarvis.thinking else { return }
        voice.replyByVoice = byVoice
        voice.stopSpeaking()
        input = ""
        chat.append(ChatMessage(role: .user, text: q))

        if Intent.isBriefing(q) {
            if byVoice { ackByVoice(command: false) }
            Task { await runBriefing(waitForTasks: false) }
            return
        }

        // Borrar nunca se hace: se responde directo, sin consultar al modelo.
        if Intent.isDelete(q) {
            chat.append(ChatMessage(role: .assistant, text: "No puedo borrar tareas. Sí puedo marcarlas como completadas, o puedes borrarlas tú en Recordatorios."))
            return
        }

        // Órdenes (crear, completar, editar): el modelo solo traduce la frase a una propuesta,
        // y nada se escribe hasta que confirmes la tarjeta.
        // La última tarea creada o cambiada (hace menos de 15 min): a ella se refiere "márcalo", "ponle…".
        let numbered = tasks.tasks.filter { !$0.done }
        var focus: (number: Int, title: String)? = nil
        if let rid = tasks.lastTouchedRid, let at = tasks.lastTouchedAt,
           Date().timeIntervalSince(at) < 900,
           let i = numbered.firstIndex(where: { $0.rid == rid }) {
            focus = (i + 1, numbered[i].title)
        }

        let heuristic = Intent.isCommand(q, hasRecentContext: focus != nil)
        // Por voz, contesta al instante con una frase guardada mientras el modelo piensa (~2,5 s).
        if byVoice { ackByVoice(command: heuristic) }
        let history = chat
        Task {
            let started = Date()
            // Si las palabras no lo delatan, el modelo decide si es una orden o solo charla:
            // así no hace falta hablar «en formato».
            var isOrder = heuristic
            if !isOrder && !Intent.isQuestion(q) {
                if let r = try? await jarvis.chat(q, history: [], system: RouterPrompt.system, json: true) {
                    isOrder = RouterPrompt.isOrder(r)
                }
                Perf.log("decidir-orden-o-charla", started)
            }
            if isOrder {
                await runOrder(q, numbered: numbered, focus: focus)
            } else {
                await runChat(q, history: history)
            }
            Perf.log("respuesta-completa", started, "orden=\(isOrder)")
        }
    }

    /// Orden (crear, completar, editar): el modelo solo traduce la frase a una propuesta,
    /// y nada se escribe hasta que confirmes la tarjeta.
    private func runOrder(_ q: String, numbered: [TaskItem], focus: (number: Int, title: String)?) async {
        guard !tasks.writable.isEmpty else {
            chat.append(ChatMessage(role: .assistant, text: "No hay ninguna lista habilitada para modificar tareas."))
            return
        }
        let writable = tasks.writable
        let system = ActionPrompt.build(now: Date(), tasks: numbered, writable: writable, focus: focus)
        let only = [ChatMessage(role: .user, text: q)]
        do {
            let reply = try await jarvis.chat(q, history: only, system: system, json: true)
            switch ActionParser.interpret(reply: reply, numbered: numbered, writable: writable,
                                          relativeDue: Intent.relativeDue(q, now: Date()), userText: q) {
            case .proposal(let p):
                chat.append(ChatMessage(role: .assistant, text: "", proposal: p))
            case .text(let t):
                chat.append(ChatMessage(role: .assistant, text: t))
            }
        } catch {
            chat.append(ChatMessage(role: .assistant, text: "No pude responder: \(error.localizedDescription)"))
        }
    }

    private func runChat(_ q: String, history: [ChatMessage]) async {
        let now = Clock.now
        let slots = calendar.access == .granted ? FreeSlots.compute(events: calendar.events, day: now, now: now) : []
        let system = ChatPrompt.system(useTasks: useData, tasks: tasks.tasks, events: calendar.events,
                                       calendarGranted: calendar.access == .granted, now: now, slots: slots)
        do {
            let reply = try await jarvis.chat(q, history: history, system: system)
            if Intent.claimsAction(reply) {
                // En charla libre no se escribe nada: no dejamos pasar un «ya lo hice» falso.
                chat.append(ChatMessage(role: .assistant, text: "No cambié nada. Dime qué tarea y qué quieres cambiar, y te muestro una tarjeta para confirmar."))
            } else {
                chat.append(ChatMessage(role: .assistant, text: reply))
            }
        } catch {
            chat.append(ChatMessage(role: .assistant, text: "No pude responder: \(error.localizedDescription)"))
        }
    }
}
