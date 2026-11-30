import Foundation
import Testing
@testable import JarvisCore

@Suite("«Quiero iniciar con…»: Jarvis confirma con qué tarea empiezas")
struct EmpezarTareaTests {
    let tareas = ["Iniciar Proyecto Power Bi", "Módulo de inversiones", "Pagar el internet"]

    @Test("la frase del chat: escoge la tarea aunque pida otra cosa en la misma frase")
    func escoge() {
        #expect(StartPick.task(in: "quiero iniciar con el módulo de inversiones y si pon mi playlist", among: tareas) == "Módulo de inversiones")
        #expect(StartPick.task(in: "empecemos con el modulo de inversiones", among: tareas) == "Módulo de inversiones")
        #expect(StartPick.task(in: "prefiero empezar por Power Bi proyecto", among: tareas) == "Iniciar Proyecto Power Bi")
    }

    @Test("sin «empezar con», o sin una tarea que coincida, no se mete (el resto sigue su camino)")
    func noEscoge() {
        #expect(StartPick.task(in: "módulo de inversiones", among: tareas) == nil)                  // solo nombrarla no es empezarla
        #expect(StartPick.task(in: "empecemos con el día de hoy", among: tareas) == nil)
        #expect(StartPick.task(in: "empecemos con Fingest", among: tareas) == nil)                  // un proyecto, no una tarea
        #expect(StartPick.task(in: "quiero iniciar con el módulo de inversiones", among: []) == nil)
    }

    @Test("la confirmación es solo confirmar")
    func confirma() {
        #expect(StartPick.confirmation("Módulo de inversiones") == "Perfecto, señor. Empezamos con «Módulo de inversiones».")
    }
}
