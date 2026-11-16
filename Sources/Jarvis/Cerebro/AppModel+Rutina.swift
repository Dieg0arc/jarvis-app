import Foundation
import JarvisCore

extension AppModel {
    /// Lo que la rutina necesita saber del día, con los datos de este momento.
    private func routineContext() -> RoutineContext {
        let now = Clock.now
        return RoutineContext(suggestion: DayBrief.suggestion(now: now, tasks: tasks.tasks, slots: freeSlots(now)))
    }

    /// Huecos libres de hoy. Si el calendario no se pudo leer no se confía en ellos (parecería que todo el día está libre).
    private func freeSlots(_ now: Date) -> [FreeSlots.Slot] {
        guard calendar.access == .granted else { return [] }
        return FreeSlots.compute(events: calendar.events, day: now, now: now)
    }

    /// Se llama con cada frase del usuario ANTES de ir al modelo. Devuelve verdadero si la rutina de la mañana
    /// se la quedó (porque está en marcha, o porque la frase era «¿estás ahí?»).
    ///
    /// La rutina solo puede hacer lo que está en `MorningRoutine.Action`: hablar, abrir algo de la lista cerrada
    /// (playlist, Meet, Webture, GitHub), marcar con qué tarea se empieza y escuchar. No escribe en tus tareas,
    /// así que no hace falta tu clic.
    func routineHandles(_ q: String) -> Bool {
        if routine.isActive {
            run(routine.hear(q, context: routineContext()))
            return true
        }
        guard MorningRoutine.isPresence(q) else { return false }
        guard voice.active else {
            chat.append(ChatMessage(role: .assistant,
                                    text: "Para la rutina de la mañana por voz, enciende el micrófono tocando el cerebro."))
            return true
        }
        run(routine.start())
        return true
    }

    /// La primera vez que se abre la app en el día, Jarvis te habla solo: saludo, tu día y la primera pregunta.
    func startSpokenDay() {
        guard voice.voiceReplies, !routine.isActive else { return }
        run(routine.beginDay())
    }

    /// Ejecuta lo que decidió el guion, en orden.
    func run(_ actions: [MorningRoutine.Action]) {
        var speech: [Spoken] = []
        var expect = false
        var finished = false
        var handOver: String?
        let links = RoutineConfig.load()
        for a in actions {
            switch a {
            case .say(let items): speech += items
            case .open(let list):
                for l in list where !links.open(l) {
                    voice.flash("No pude abrir «\(l.rawValue)»: revisa routine.json en openjarvis-local.")
                }
            case .focus(let rid):
                // «La tarea de ahora»: a ella se refiere lo que digas después («ya terminé», «ponle prioridad alta»…).
                tasks.lastTouchedRid = rid
                tasks.lastTouchedAt = Date()
            case .handOver(let text): handOver = text
            case .expectAnswer: expect = true
            case .finish: finished = true
            }
        }

        // El día se cuenta ahora, con las tareas y la agenda de este momento, y se ve también en pantalla.
        if speech.contains(.summary) {
            let now = Clock.now
            let text = DayBrief.spoken(now: now, tasks: tasks.tasks.filter { !$0.done }, events: calendar.events,
                                       calendar: calendar.access, slots: freeSlots(now))
            speech = speech.map { $0 == .summary ? .text(text) : $0 }
            chat.append(ChatMessage(role: .assistant, text: text))
        }
        // Lo que se pregunta o propone también queda escrito, para poder contestar sin voz.
        for case .text(let t) in speech where !t.hasPrefix("Hoy es ") {
            if !chat.contains(where: { $0.text == t }) { chat.append(ChatMessage(role: .assistant, text: t)) }
        }

        voice.replyByVoice = false      // la rutina habla por su cuenta; no se repite lo que aparece en el chat
        if !speech.isEmpty { voice.say(speech) }
        if finished {
            routineToken += 1
            voice.awake = false
        } else if expect {
            voice.expectAnswer()
            armTimers()
        }
        // Lo que dijiste y no era para la rutina («quiero avanzar el proyecto de inglés») lo entiende el chat normal.
        if let text = handOver {
            input = text
            sendMessage(byVoice: voice.active)
        }
    }

    /// Con el micrófono encendido: si nadie contesta, se repite la pregunta una vez y luego la rutina se rinde.
    /// Sin micrófono: la rutina se guarda 3 minutos por si contestas escribiendo, y luego se olvida.
    private func armTimers() {
        routineToken += 1
        let token = routineToken
        Task { [weak self] in
            guard let self else { return }
            if self.voice.active {
                // Primero termina de hablar; después se le da un rato para contestar.
                while self.voice.speaking { try? await Task.sleep(nanoseconds: 300_000_000) }
                try? await Task.sleep(nanoseconds: 16_000_000_000)
                guard token == self.routineToken, self.routine.isActive else { return }
                self.run(self.routine.silence(context: self.routineContext()))
            } else {
                try? await Task.sleep(nanoseconds: 180_000_000_000)
                guard token == self.routineToken, self.routine.isActive else { return }
                self.routine = MorningRoutine()
            }
        }
    }

    /// Responde al instante con la voz de Ultron mientras el modelo piensa (la respuesta de verdad llega después).
    func ackByVoice(command: Bool) {
        voice.say([.phrase(Phrases.randomAck(forCommand: command))])
    }
}
