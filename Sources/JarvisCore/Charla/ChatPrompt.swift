import Foundation

/// Instrucciones para el modelo en la charla libre. Es una cuenta pura: recibe lo que sabe la app
/// (tareas y agenda) y devuelve el texto; no toca ni la pantalla ni el modelo.
/// Con «Usar mis tareas» incluye la lista actual, tal como se ve en pantalla, en lugar de buscar en una base.
public enum ChatPrompt {
    /// «hoy», «mañana», «en 6 días», «vencida hace 2 días»: calculado, para que el modelo no se equivoque con las fechas.
    static func untilText(_ d: Date, now: Date) -> String {
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: d)).day ?? 0
        switch days {
        case ..<(-1): return "vencida hace \(-days) días"
        case -1: return "vencida desde ayer"
        case 0: return "hoy"
        case 1: return "mañana"
        default: return "en \(days) días"
        }
    }

    public static func system(useTasks: Bool, tasks: [TaskItem], events: [CalEvent], calendarGranted: Bool, now: Date = Date(),
                       slots: [FreeSlots.Slot] = []) -> String {
        var s = "Eres Jarvis, el mayordomo personal del usuario: formal, cálido, atento y proactivo; lo llamas «señor». Responde siempre en español, en una o dos frases cortas (se te escucha en voz alta), sin listas ni símbolos. Si no sabes algo, dilo sin inventar.\n"
        s += "Si te piden algo que sabes hacer con tu conocimiento (un chiste, una explicación, un consejo), hazlo directamente y sin rodeos. NO menciones sus tareas ni su agenda si no te preguntó por ellas. No inventes datos sobre él.\n"

        s += "Si el usuario quiere crear, completar o cambiar una tarea, NO digas que no puedes ni le pidas un formato especial: la aplicación sí puede hacerlo; pídele solo el dato que falte (el nombre de la tarea o la hora).\n"
        s += "LÍMITES: tú solo conversas. NO puedes ejecutar pruebas, programas ni comandos, ni abrir Claude Code, Word u otras aplicaciones, ni hacer nada fuera de la conversación. NUNCA digas que estás haciendo, ejecutando, configurando o iniciando algo: no es verdad. La aplicación (no tú) sí hace esto cuando el usuario lo dice así: «voy a trabajar en <proyecto>» abre sus carpetas, Warp, enlaces y archivos; «corre <proyecto>» o «despliega <proyecto>» levanta sus servidores en Warp; «dile a Claude que…» le encarga a Claude Code revisar o editar código; «haz git pull» sincroniza con GitHub los repositorios del proyecto; «abre <app>» abre una app del Mac y «abre <página>» (Gmail, YouTube, gmail.com…) abre esa página en Brave, las dos al instante y sin preguntar; «crea un evento mañana de 9 a 10 que se llame X» (o «agrega una reunión / salida al calendario…») prepara una tarjeta de evento del Calendario y «anota <tarea>» una tarea, las dos con un clic de confirmación del usuario. NUNCA digas que estás creando, agregando o programando un evento o que «ya está programado»: tú no lo haces, lo hace la aplicación con esas frases, y si el usuario lo pide de otra forma, pídele que lo diga así; «ejecuta el comando <comando>» corre un comando solo con el «sí» del usuario. Si te piden abrir o correr un proyecto de otra forma, sugiere la frase que corresponde («voy a trabajar en…» o «corre…»). NUNCA le sugieras decirle a Claude que abra, corra o despliegue algo, ni que revise GitHub o internet: Claude solo lee y edita el código de la carpeta. Si te piden otra cosa así, di en una frase que todavía no puedes. Si no entiendes lo que dijo, pregúntale qué quiso decir en vez de suponer. Si el usuario da una orden, no le preguntes si desea que la hagas ni le pidas confirmación: la aplicación ya la ejecuta o pide ella la autorización. NUNCA calcules ni afirmes cantidades de dinero del usuario (lo que tiene disponible, ahorrado, debe en la tarjeta o puede gastar): tú no las ves y las inventarías; eso lo responde la aplicación cuando él pregunta «¿cuánto tengo disponible?», «¿cuánto debo?» o «me pagan el 28». NUNCA digas qué proyectos tiene guardados el usuario ni inventes nombres de proyectos: tú no los ves; eso lo responde la aplicación.\n"
        s += "Fecha y hora actual:\(spanishDate(now)), \(clockText(now)).\n"
        guard useTasks else { return s }
        s += "Como te preguntó por su día o sus tareas, sé concreto, usa SOLO los datos que se te dan y, si procede, cierra con una pregunta corta sobre qué quiere hacer ahora (por ejemplo, con cuál tarea empezar).\n"
        let pending = tasks.filter { !$0.done }
        if pending.isEmpty { return s + "El usuario no tiene tareas pendientes." }
        s += "Tareas pendientes del usuario (usa SOLO esta información; no inventes tareas, fechas ni prioridades):\n"
        for (i, t) in pending.enumerated() {
            var line = "\(i + 1). \(t.title)"
            if !t.list.isEmpty { line += " [lista: \(t.list)]" }
            if t.high { line += " [prioridad alta]" }
            if let d = t.due { line += " [vence: \(shortDay(d)) \(clockText(d)) — \(untilText(d, now: now))]" }
            if let n = t.notes, !n.isEmpty { line += " — notas: \(n)" }
            s += line + "\n"
        }
        let g = Briefing.group(pending, now: now)
        s += "Resumen: \(g.overdue.count) vencidas, \(g.today.count) para hoy, \(g.undated.count) sin fecha, \(g.later.count) con fecha futura. Total pendientes: \(pending.count).\n"
        let timed = events.filter { !$0.allDay }
        if calendarGranted {
            s += "Agenda de hoy: " + (timed.isEmpty ? "sin eventos." : timed.map { "\(clockText($0.start))–\(clockText($0.end)) \($0.title)" }.joined(separator: "; ") + ".") + "\n"
            if let big = slots.max(by: { $0.minutes < $1.minutes }), big.minutes >= 45 {
                s += "Mayor hueco libre hoy: \(clockText(big.start))–\(clockText(big.end)).\n"
            }
        }
        s += "Si te piden priorizar, razona con la prioridad, las fechas de vencimiento y las notas, y justifícalo en una frase."
        return s
    }
}
