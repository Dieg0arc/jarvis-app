import Foundation
import Testing
@testable import JarvisCore

@Suite("Wake: la palabra «Jarvis» y la conversación fluida")
struct WakeTests {
    // MARK: Al inicio (lo que ya funcionaba tiene que seguir funcionando)

    @Test("«Jarvis» al inicio, con las variantes que escribe el dictado")
    func alInicio() {
        let casos: [(String, Bool, String)] = [
            ("Jarvis, quiero un café", true, "quiero un café"),
            ("Jarvis", true, ""),
            ("Oye Jarvis qué tengo hoy", true, "qué tengo hoy"),
            ("Bien Jarvis, ¿cómo estás?", true, "cómo estás"),
            ("Yarvis recuérdame llamar a mi papá", true, "recuérdame llamar a mi papá"),
            ("Harvis, dime mis tareas.", true, "dime mis tareas"),
            ("Jarbis marca como hecha la de inglés", true, "marca como hecha la de inglés"),
        ]
        for (texto, llamo, orden) in casos {
            let r = Wake.parse(texto)
            #expect(r.called == llamo && r.command == orden, "«\(texto)» -> \(r)")
        }
    }

    @Test("Sin «Jarvis» no es para él")
    func sinJarvis() {
        for texto in ["ay qué rico un café", "hoy tengo que estudiar para el examen de ética",
                      "recuérdame llamar a mi papá mañana a las cinco", "el servicio es muy bueno", ""] {
            #expect(!Wake.parse(texto).called, "«\(texto)»")
        }
    }

    // MARK: Al final (lo nuevo)

    @Test("«Jarvis» al final también lo llama: «…en Fingest, Jarvis»")
    func alFinal() {
        let a = Wake.parse("voy a trabajar en Fingest, Jarvis")
        #expect(a.called && a.command == "voy a trabajar en Fingest")
        let b = Wake.parse("abre mi playlist por favor Jarvis")
        #expect(b.called && b.command == "abre mi playlist por favor")
        let c = Wake.parse("Qué tengo hoy, Yarvis.")
        #expect(c.called && c.command == "Qué tengo hoy")
    }

    @Test("En medio de una frase NO cuenta (puede ser una charla con otra persona)")
    func enMedio() {
        for texto in ["ayer le puse Jarvis a mi asistente nuevo", "el proyecto que más me gusta se llama Jarvis y quedó bien"] {
            #expect(!Wake.parse(texto).called, "«\(texto)»")
        }
    }

    // MARK: Cerrar la conversación

    @Test("«Eso es todo» y parecidos cierran la conversación")
    func cierra() {
        for texto in ["Eso es todo", "eso es todo.", "Nada más, gracias", "ya está", "Por ahora es todo", "eso sería todo, gracias"] {
            #expect(Wake.closesConversation(texto), "«\(texto)»")
        }
    }

    @Test("Una orden de verdad nunca se confunde con un cierre")
    func noCierra() {
        for texto in ["", "eso es todo, abre moodle", "nada más quiero mi playlist", "qué tengo hoy", "gracias", "ya terminé la tarea de inglés"] {
            #expect(!Wake.closesConversation(texto), "«\(texto)»")
        }
    }

    // MARK: Tiempos

    @Test("Los tiempos tienen sentido entre sí")
    func tiempos() {
        #expect(Wake.endOfSpeechSilence < 2.0)                          // más rápido que antes
        #expect(Wake.endOfSpeechSilence < Wake.staleText)
        #expect(Wake.conversationWindow < Wake.thinkingGrace)           // da margen a que el modelo conteste
    }
}
