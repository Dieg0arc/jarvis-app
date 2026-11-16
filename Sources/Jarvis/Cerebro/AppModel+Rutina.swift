import Foundation
import JarvisCore

extension AppModel {
    /// Se llama con cada frase del usuario ANTES de ir al modelo. Devuelve verdadero si la rutina de la mañana
    /// se la quedó (porque está en marcha, o porque la frase era «¿estás ahí?»).
    ///
    /// La rutina solo puede hacer lo que está en `MorningRoutine.Action`: hablar, abrir algo de la lista cerrada
    /// (playlist, Meet, Webture, GitHub) y escuchar. No toca tus tareas, así que no hace falta tu clic.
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

    /// Ejecuta lo que decidió el guion, en orden.
    func run(_ actions: [MorningRoutine.Action]) {
        var speech: [Spoken] = []
        var expect = false
        var finished = false
        let links = RoutineConfig.load()
        for a in actions {
            switch a {
            case .say(let items): speech += items
            case .open(let list):
                for l in list where !links.open(l) {
                    voice.flash("No pude abrir «\(l.rawValue)»: revisa routine.json en openjarvis-local.")
                }
            case .expectAnswer: expect = true
            case .finish: finished = true
            }
        }

        // El resumen se arma ahora, con las tareas y la agenda de este momento, y se ve también en pantalla.
        if speech.contains(.summary) {
            let text = Briefing.spoken(now: Clock.now, tasks: tasks.tasks.filter { !$0.done },
                                       events: calendar.events, calendar: calendar.access)
            speech = speech.map { $0 == .summary ? .text(text) : $0 }
            if !text.isEmpty { chat.append(ChatMessage(role: .assistant, text: text)) }
        }

        voice.replyByVoice = false      // la rutina habla por su cuenta; no se repite lo que aparece en el chat
        if !speech.isEmpty { voice.say(speech) }
        if finished {
            routineToken += 1
            voice.awake = false
        } else if expect {
            voice.expectAnswer()
            armSilenceTimer()
        }
    }

    /// Si nadie contesta, se repite la pregunta una vez y luego la rutina se rinde.
    private func armSilenceTimer() {
        routineToken += 1
        let token = routineToken
        Task { [weak self] in
            // Primero termina de hablar; después se le da un rato para contestar.
            while let self, self.voice.speaking { try? await Task.sleep(nanoseconds: 300_000_000) }
            try? await Task.sleep(nanoseconds: 16_000_000_000)
            guard let self, token == self.routineToken, self.routine.isActive else { return }
            self.run(self.routine.silence())
        }
    }

    /// Responde al instante con la voz de Ultron mientras el modelo piensa (la respuesta de verdad llega después).
    func ackByVoice(command: Bool) {
        voice.say([.phrase(Phrases.randomAck(forCommand: command))])
    }
}
