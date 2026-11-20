import Foundation
import JarvisCore

extension AppModel {
    /// Huecos libres de hoy. Si el calendario no se pudo leer no se confía en ellos (parecería que todo el día está libre).
    func freeSlots(_ now: Date) -> [FreeSlots.Slot] {
        guard calendar.access == .granted else { return [] }
        return FreeSlots.compute(events: calendar.events, day: now, now: now)
    }

    /// Se llama con cada frase del usuario ANTES de ir al modelo. Devuelve verdadero si la rutina de la mañana
    /// se la quedó (porque está en marcha, o porque la frase era «¿estás ahí?»).
    ///
    /// La rutina solo puede hacer lo que está en `MorningRoutine.Action`: hablar, abrir algo de la lista cerrada
    /// (playlist, Moodle, Q10, GitHub), marcar con qué tarea se empieza y escuchar. No escribe en tus tareas,
    /// así que no hace falta tu clic.
    func routineHandles(_ q: String) -> Bool {
        if routine.isActive {
            run(routine.hear(q))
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

    /// Cuando enciendes el micrófono (tocas el cerebro) por primera vez desde que abriste la app, Jarvis dice algo corto
    /// («Ya estoy encendido, señor. ¿Qué quiere hacer?») y espera tu orden: no te interrumpe con preguntas. Lo que ofrece
    /// (playlist, agenda, tareas de hoy) viene DESPUÉS de hacer lo que pediste.
    /// Al abrir la app NO habla solo: puedes estar en una reunión. Una vez por apertura.
    func startSpokenDayWhenListening() async {
        for _ in 0..<60 where !voice.active { try? await Task.sleep(nanoseconds: 200_000_000) }   // hasta que el micrófono arranque
        guard voice.active, !spokenDayDone else { return }
        spokenDayDone = true
        startSpokenDay()
    }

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
        var offerAfter: String?
        let links = RoutineConfig.load()
        for a in actions {
            switch a {
            case .say(let items): speech += items
            case .open(let list):
                for l in list where !links.open(l) {
                    voice.flash("No pude abrir «\(l.rawValue)»: revisa routine.json en openjarvis-local.")
                }
            case .handOver(let text): handOver = text
            case .offerFollowUps(let goal): offerAfter = goal
            case .expectAnswer: expect = true
            case .finish: finished = true
            }
        }

        // Lo que se dice queda también escrito, para poder contestar sin voz.
        for case .text(let t) in speech {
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
        // Lo que dijiste («voy a trabajar en Fingest», «quiero avanzar inglés») lo hace el chat normal, con sus mismas reglas.
        if let text = handOver {
            input = text
            sendMessage(byVoice: voice.active)
        }
        if let goal = offerAfter { scheduleFollowUps(after: goal) }
    }

    /// Cuando Jarvis termine de hacer y decir lo que pediste, hace la primera pregunta (playlist → agenda → tareas de hoy).
    /// No interrumpe si ya hay otra pregunta esperando tu respuesta (guardar un proyecto, novedades, la playlist del proyecto).
    func scheduleFollowUps(after goal: String) {
        routineToken += 1
        let token = routineToken
        Task { [weak self] in
            guard let self else { return }
            try? await Task.sleep(nanoseconds: 1_200_000_000)             // da tiempo a que empiece a contestar
            for _ in 0..<400 where self.jarvis.thinking || self.voice.speaking { try? await Task.sleep(nanoseconds: 300_000_000) }
            guard token == self.routineToken, !self.routine.isActive else { return }
            self.offerFollowUps(after: goal)
        }
    }

    func offerFollowUps(after goal: String) {
        guard followUps.isEmpty, pendingProject == nil, !awaitingNewsKind, !protocolRunning, pendingProtocol == nil else { return }
        guard FollowUp.isStart(goal) else { return }        // solo después de «empecemos con…»: las demás órdenes se hacen y ya
        let chain = FollowUp.chain(after: goal)
        guard let first = chain.first else { return }
        followUps = chain
        if voice.active { voice.replyByVoice = true }
        chat.append(ChatMessage(role: .assistant, text: first.question))
    }

    /// Con el micrófono encendido: si nadie contesta, se repite la pregunta una vez y luego la rutina se rinde.
    /// Sin micrófono: la rutina se guarda 3 minutos por si contestas escribiendo, y luego se olvida.
    func armTimers() {
        routineToken += 1
        let token = routineToken
        Task { [weak self] in
            guard let self else { return }
            if self.voice.active {
                // Primero termina de hablar; después se le da un rato para contestar.
                while self.voice.speaking { try? await Task.sleep(nanoseconds: 300_000_000) }
                try? await Task.sleep(nanoseconds: 16_000_000_000)
                guard token == self.routineToken, self.routine.isActive else { return }
                self.run(self.routine.silence())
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
