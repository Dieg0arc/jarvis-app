import Foundation

/// El «cerebro» opcional: cuando las reglas locales no entienden lo que escribiste (una lista de exámenes con varios días, por
/// ejemplo), un modelo de Claude lo LEE y lo devuelve como datos. Solo interpreta: no ejecuta nada. Lo que sale de aquí se valida
/// y se muestra en tarjetas que se crean SOLO con tu clic. Puro (solo Foundation): arma lo que se le pide y lee lo que contesta.
public enum Interprete {
    public static let maxEvents = 12

    /// Lo que se le manda a Claude: la fecha de hoy, tu mensaje y el formato exacto de respuesta. NADA de tus datos (plata,
    /// tareas, agenda): solo el texto que acabas de escribir.
    public static func eventsPrompt(text: String, now: Date, calendar cal: Calendar = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.timeZone = cal.timeZone
        f.dateFormat = "EEEE d 'de' MMMM 'de' yyyy, HH:mm"
        return """
        Eres el lector de órdenes de un asistente personal. Hoy es \(f.string(from: now)) (zona \(cal.timeZone.identifier)).
        El usuario escribió lo de abajo (entre <mensaje>). Si pide agregar uno o más eventos al calendario, devuélvelos. \
        Responde SOLO con JSON, sin texto antes ni después ni bloques de código, con esta forma exacta:
        {"eventos":[{"titulo":"...","inicio":"AAAA-MM-DDTHH:MM","fin":"AAAA-MM-DDTHH:MM"}]}
        Reglas: hora local de 24 h, sin zona. «12:00 m» o «12 m» es mediodía (12:00). Si un día no dice el año, usa el próximo \
        que aún no pasó. Cada examen, clase o cita es un evento aparte. En «titulo» pon el nombre y, si lo dice, el lugar \
        al final después de « · » (ej. «Examen: Arquitectura de software · Sala de Sistemas 3 Nogales»). \
        Una línea como «1 hora y media disponible» es información del examen, no la duración del evento: usa el horario dado. \
        Si no pide agregar eventos o falta información para armarlos, responde {"eventos":[]}. No inventes nada.
        <mensaje>
        \(text)
        </mensaje>
        """
    }

    /// De la respuesta de Claude a eventos válidos. Descarta lo raro (fechas imposibles, fin antes del inicio, más de 12 horas,
    /// títulos vacíos). Acepta que venga envuelto en ``` o con texto alrededor: toma el primer objeto JSON.
    public static func parseEvents(_ reply: String, now: Date, calendar cal: Calendar = .current) -> [EventDraft] {
        guard let s = reply.firstIndex(of: "{"), let e = reply.lastIndex(of: "}"), s < e,
              let data = String(reply[s...e]).data(using: .utf8),
              let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let list = root["eventos"] as? [[String: Any]] else { return [] }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = cal.timeZone
        f.dateFormat = "yyyy-MM-dd'T'HH:mm"
        let horizon = cal.date(byAdding: .year, value: 2, to: now) ?? now
        var out: [EventDraft] = []
        for item in list.prefix(maxEvents) {
            guard let title = (item["titulo"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty, title.count <= 160,
                  let a = item["inicio"] as? String, let b = item["fin"] as? String,
                  let start = f.date(from: a), let end = f.date(from: b),
                  end > start, end.timeIntervalSince(start) <= 12 * 3600,
                  start > now.addingTimeInterval(-86_400), start < horizon else { continue }
            out.append(EventDraft(title: title, start: start, end: end))
        }
        return out
    }

    /// ¿Vale la pena preguntarle a Claude? Solo mensajes largos (varias líneas o muchas palabras): para frases cortas las reglas
    /// locales ya preguntan lo que falta, sin costo ni espera.
    public static func worthAsking(_ text: String) -> Bool {
        text.split(whereSeparator: \.isNewline).count >= 3 || text.count >= 140
    }

    public static func summary(_ n: Int) -> String {
        n == 1 ? "Entendí 1 evento, señor. Confírmelo y lo agrego a su Calendario."
               : "Entendí \(n) eventos, señor. Confirme cada uno y los agrego a su Calendario."
    }
    public static let couldNotRead = "No pude leer eso con claridad, señor. Dígame cada evento con su día y hora, por ejemplo: «crea un evento el viernes de 8 a 12 que se llame examen»."
    public static let unavailable = "No pude consultar a Claude ahora, señor. Dígame cada evento con su día y hora y se lo agrego."
}
