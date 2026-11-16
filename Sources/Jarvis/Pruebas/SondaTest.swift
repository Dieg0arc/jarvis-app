import Foundation
import JarvisCore

/// JARVIS_SELFTEST=sonda [JARVIS_SONDA="frase 1|frase 2"]: pasa frases por el MISMO camino de decisión que usa Jarvis y
/// muestra qué decide en cada paso. SOLO LEE: no escribe en tus tareas, no abre nada, no habla.
@MainActor
enum SondaTest {
    static let frasesPorDefecto = [
        "cómo estás", "hola", "gracias", "cuéntame un chiste", "qué opinas de mi día",
        "reproduce mi playlist", "pon mi playlist", "pon música", "abre trabajo", "empecemos con trabajo", "abre las páginas",
        "tengo esto pendiente: llamar al banco", "crea una tarea: comprar café", "regístrame esa tarea",
        "qué tengo hoy", "apaga el micrófono",
    ]

    static func run() async {
        let env = ProcessInfo.processInfo.environment["JARVIS_SONDA"]
        let frases = env?.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) } ?? frasesPorDefecto
        let tasks = TaskStore()
        tasks.load()
        let cal = CalendarStore()
        await cal.load()
        let jarvis = JarvisClient()
        await jarvis.checkStatus()
        print("modelo: \(jarvis.model.isEmpty ? "(sin respuesta)" : jarvis.model) | tareas: \(tasks.tasks.count) | listas permitidas: \(tasks.writable.sorted())\n")

        let now = Clock.now
        let numbered = tasks.tasks.filter { !$0.done }
        for q in frases {
            var paso = ""
            if MorningRoutine.isPresence(q) { print("«\(q)»\n   → la rutina de la mañana\n"); continue }
            if QuickAnswers.answer(q, now: now, tasks: tasks.tasks, events: cal.events, calendar: cal.access) != nil {
                print("«\(q)»\n   → respuesta directa del código (sin modelo)\n"); continue
            }
            if Intent.isDelete(q) { print("«\(q)»\n   → rechazo de borrado\n"); continue }
            if Intent.isBriefing(q) { print("«\(q)»\n   → resumen del día\n"); continue }
            let heuristic = Intent.isCommand(q, hasRecentContext: false)
            paso += "palabras de orden: \(heuristic ? "SÍ" : "no")"
            var isOrder = heuristic
            if !isOrder && !Intent.isQuestion(q) {
                if let r = try? await jarvis.chat(q, history: [], system: RouterPrompt.system, json: true) {
                    isOrder = RouterPrompt.isOrder(r)
                    paso += " | el modelo la clasifica como \(isOrder ? "ORDEN" : "charla")"
                }
            } else if !isOrder {
                paso += " | es pregunta → charla"
            }
            print("«\(q)»\n   \(paso)")
            if isOrder {
                let system = ActionPrompt.build(now: now, tasks: numbered, writable: tasks.writable)
                let reply = (try? await jarvis.chat(q, history: [ChatMessage(role: .user, text: q)], system: system, json: true)) ?? "(sin respuesta)"
                switch ActionParser.interpret(reply: reply, numbered: numbered, writable: tasks.writable,
                                              relativeDue: Intent.relativeDue(q, now: now), userText: q, now: now) {
                case .proposal(let p): print("   → TARJETA para confirmar: \(p.headline) | \(p.lines.joined(separator: " | "))")
                case .text(let t): print("   → texto: \(t.prefix(140))")
                }
            } else {
                let system = ChatPrompt.system(useTasks: true, tasks: tasks.tasks, events: cal.events, calendarGranted: cal.access == .granted, now: now)
                let reply = (try? await jarvis.chat(q, history: [], system: system)) ?? "(sin respuesta)"
                print("   → responde: «\(reply.prefix(200))»")
            }
            print()
        }
    }
}
