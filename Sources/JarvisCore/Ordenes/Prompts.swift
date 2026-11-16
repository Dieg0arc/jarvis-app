import Foundation

// MARK: - ¿Es una orden o es charla? (lo decide el modelo, no una lista de palabras)

public enum RouterPrompt {
    public static let system = """
    Clasificas mensajes para un asistente de tareas. Decide si el usuario le PIDE a la app crear, completar, \
    cambiar o reprogramar una tarea (orden), o si solo conversa, saluda o pregunta (charla).
    Responde ÚNICAMENTE con JSON: {"intent":"orden"} o {"intent":"charla"}.
    Ejemplos:
    necesito que me agregues una tarea para dentro de cinco minutos que se llame presupuestos -> {"intent":"orden"}
    deberías poner Claude para mañana -> {"intent":"orden"}
    ya hice lo de inglés -> {"intent":"orden"}
    me haces una tarea para el lunes que diga estudiar -> {"intent":"orden"}
    hola cómo estás -> {"intent":"charla"}
    cuál es mi tarea más urgente -> {"intent":"charla"}
    qué opinas de organizar mejor el día -> {"intent":"charla"}
    gracias -> {"intent":"charla"}
    """

    public static func isOrder(_ reply: String) -> Bool {
        guard let obj = ActionParser.extractJSON(reply),
              let v = (obj["intent"] as? String)?.lowercased() else { return false }
        return v.hasPrefix("orden")
    }
}

// MARK: - Instrucciones para el modelo (modo orden)

public enum ActionPrompt {
    public static func build(now: Date, tasks: [TaskItem], writable: Set<String>,
                      focus: (number: Int, title: String)? = nil) -> String {
        let cal = Calendar.current
        let weekday = DateFormatter()
        weekday.locale = Locale(identifier: "es_ES")
        weekday.dateFormat = "EEEE"
        let iso = DateFormatter()
        iso.locale = Locale(identifier: "en_US_POSIX")
        iso.dateFormat = "yyyy-MM-dd"
        let hm = DateFormatter()
        hm.locale = Locale(identifier: "en_US_POSIX")
        hm.dateFormat = "HH:mm"

        var days: [String] = []
        for i in 0..<8 {
            guard let d = cal.date(byAdding: .day, value: i, to: now) else { continue }
            let label = i == 0 ? "hoy" : (i == 1 ? "mañana" : weekday.string(from: d))
            days.append("\(label) = \(iso.string(from: d))")
        }
        let tomorrow = iso.string(from: cal.date(byAdding: .day, value: 1, to: now) ?? now)

        var list = ""
        for (i, t) in tasks.enumerated() {
            var line = "\(i + 1). \(t.title)"
            if !t.list.isEmpty { line += " [lista: \(t.list)]" }
            if t.rid.isEmpty || !writable.contains(t.list) { line += " [SOLO LECTURA]" }
            if t.priority != "ninguna" { line += " [prioridad \(t.priority)]" }
            if let d = t.due { line += " [vence: \(iso.string(from: d)) \(hm.string(from: d))]" }
            list += line + "\n"
        }
        if list.isEmpty { list = "(no hay tareas pendientes)\n" }

        // La última tarea que se creó o cambió: a ella se refieren las correcciones sin nombre.
        var focusText = ""
        var focusExample = ""
        if let f = focus {
            focusText = "Última tarea tratada: número \(f.number) («\(f.title)»). Si el usuario corrige algo sin nombrar una tarea (\"perdón, mejor para hoy\", \"márcalo como urgente\", \"ponle...\"), se refiere a ESA tarea y la acción es \"update\". Si el usuario no menciona el nombre de ninguna tarea concreta (dice \"la tarea\", \"esa\", \"ésta\"), usa SIEMPRE el número \(f.number). Si nombra otra tarea, usa el número de la que nombra.\n"
            focusExample = "\nUsuario: perdón, mejor para hoy a las 4:37 pm y márcalo como urgente\n{\"action\":\"update\",\"task\":\(f.number),\"due\":\"\(iso.string(from: now)) 16:37\",\"priority\":\"alta\"}"
        }

        return """
        Eres Jarvis, el asistente personal del usuario. El usuario te da una ORDEN sobre sus tareas.
        Responde ÚNICAMENTE con un objeto JSON, sin texto antes ni después y sin bloques de código.

        Ahora son las \(hm.string(from: now)) del día \(iso.string(from: now)).
        Calendario: \(days.joined(separator: "; ")).
        Las fechas van en el formato "AAAA-MM-DD HH:MM" (24 horas). Si el usuario no dice la hora, usa 09:00.
        Si dice "dentro de N minutos u horas", súmalo a la hora actual.

        Acciones posibles:
        1. Crear una tarea nueva: {"action":"create","title":"...","due":"AAAA-MM-DD HH:MM","priority":"alta|media|baja|ninguna","notes":"..."} (due, priority y notes son opcionales)
        2. Marcar una tarea como completada: {"action":"complete","task":NUMERO}
        3. Cambiar una tarea: {"action":"update","task":NUMERO,"title":"...","due":"AAAA-MM-DD HH:MM","priority":"...","notes":"..."} (incluye SOLO lo que cambia)
        "task" es el NUMERO de la tarea en la lista de abajo, el de la tarea cuyo título el usuario menciona. No inventes números.
        "urgente", "importante" o "prioritaria" significan priority "alta".

        Tareas pendientes:
        \(list)\(focusText)
        Ejemplos:
        Usuario: recuérdame llamar a mi mamá mañana a las 5 de la tarde
        {"action":"create","title":"Llamar a mi mamá","due":"\(tomorrow) 17:00"}
        Usuario: ya terminé la 2
        {"action":"complete","task":2}
        Usuario: cambia la prioridad de la 1 a alta
        {"action":"update","task":1,"priority":"alta"}\(focusExample)
        """
    }
}
