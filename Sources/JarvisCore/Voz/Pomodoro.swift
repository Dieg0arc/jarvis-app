import Foundation

/// La técnica Pomodoro: bloques de 25 minutos de enfoque con descansos de 5, y cada 4.º descanso es largo (15).
/// Diego dice cuánto tiempo tiene para la tarea y `PomodoroPlan` reparte ese tiempo en bloques.
/// Puro: solo cuenta el tiempo y decide qué sigue. Quien lo usa (`PomodoroStore`) pone el reloj, la ventana y los avisos.
public enum PomodoroPhase: String, Equatable, Sendable {
    case focus, shortBreak, longBreak

    public var standardMinutes: Int {
        switch self { case .focus: return 25; case .shortBreak: return 5; case .longBreak: return 15 }
    }
    public var name: String {
        switch self { case .focus: return "Enfoque"; case .shortBreak: return "Descanso"; case .longBreak: return "Descanso largo" }
    }
}

public struct PomodoroBlock: Equatable, Sendable {
    public let phase: PomodoroPhase
    public let minutes: Int
    public init(_ phase: PomodoroPhase, _ minutes: Int) { self.phase = phase; self.minutes = minutes }
}

public enum PomodoroPlan {
    public static let minTotal = 5
    public static let maxTotal = 480
    public static let longBreakEvery = 4

    /// Reparte `totalMinutes` en enfoque y descansos, sin pasarse del tiempo y sin terminar en un descanso.
    /// Un sobrante corto (menos de 10 min) se suma al último enfoque en vez de dejarlo suelto: 60 min = 25 + 5 + 30.
    public static func blocks(totalMinutes: Int) -> [PomodoroBlock] {
        var left = min(max(totalMinutes, minTotal), maxTotal)
        var out: [PomodoroBlock] = []
        var done = 0
        while left > 0 {
            let focus = left <= 34 ? left : 25
            out.append(PomodoroBlock(.focus, focus))
            left -= focus
            done += 1
            let phase: PomodoroPhase = done % longBreakEvery == 0 ? .longBreak : .shortBreak
            let rest = phase.standardMinutes
            guard left >= rest + 10 else { break }
            out.append(PomodoroBlock(phase, rest))
            left -= rest
        }
        return out
    }
}

public struct PomodoroSession: Equatable, Sendable {
    /// La tarea en la que trabajas (vacío = sin tarea).
    public let task: String
    public let blocks: [PomodoroBlock]
    /// El bloque en curso.
    public let index: Int
    public let start: Date

    public static func begin(task: String, totalMinutes: Int, now: Date) -> PomodoroSession {
        PomodoroSession(task: task, blocks: PomodoroPlan.blocks(totalMinutes: totalMinutes), index: 0, start: now)
    }

    public var current: PomodoroBlock { blocks[index] }
    public var phase: PomodoroPhase { current.phase }
    public var end: Date { start.addingTimeInterval(TimeInterval(current.minutes * 60)) }
    /// Cuándo termina todo lo planeado.
    public var planEnd: Date { end.addingTimeInterval(TimeInterval(blocks[(index + 1)...].reduce(0) { $0 + $1.minutes } * 60)) }

    /// «Pomodoro 2 de 3»: el número del enfoque en curso (o del último, si estás en un descanso) y cuántos hay.
    public var focusNumber: Int { max(1, blocks[...index].filter { $0.phase == .focus }.count) }
    public var focusTotal: Int { blocks.filter { $0.phase == .focus }.count }

    public func remaining(now: Date) -> TimeInterval { max(0, end.timeIntervalSince(now)) }
    public func isOver(now: Date) -> Bool { now >= end }
    /// 0…1: cuánto va del bloque en curso.
    public func progress(now: Date) -> Double {
        let total = TimeInterval(current.minutes * 60)
        return total > 0 ? min(1, max(0, now.timeIntervalSince(start) / total)) : 1
    }

    /// El bloque que sigue (empieza justo cuando termina este, sin deriva), o nil si ya se cumplió todo el tiempo.
    public func next() -> PomodoroSession? {
        guard index + 1 < blocks.count else { return nil }
        return PomodoroSession(task: task, blocks: blocks, index: index + 1, start: end)
    }

    /// Lo mismo corrido `seconds` hacia adelante: es lo que se hace al reanudar tras una pausa (la pausa no gasta tiempo).
    public func shifted(by seconds: TimeInterval) -> PomodoroSession {
        PomodoroSession(task: task, blocks: blocks, index: index, start: start.addingTimeInterval(seconds))
    }

    /// Salta al bloque que sigue empezando ahora (lo que sobraba del actual se pierde). nil si ya era el último.
    public func skipping(now: Date) -> PomodoroSession? {
        guard index + 1 < blocks.count else { return nil }
        return PomodoroSession(task: task, blocks: blocks, index: index + 1, start: now)
    }

    /// Cuántos enfoques ya terminaron (para los puntitos de la ventana).
    public var focusFinished: Int { blocks[..<index].filter { $0.phase == .focus }.count }

    /// «24:59».
    public static func clock(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds.rounded(.up)))
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    /// Lo que dice el aviso del Mac cuando este bloque termina.
    public var endNotice: (title: String, body: String) {
        let what = task.isEmpty ? "" : " de «\(task)»"
        guard let n = next() else {
            return ("Pomodoro completo", "Cumplió su tiempo\(what). Buen trabajo, señor.")
        }
        switch phase {
        case .focus: return ("Pomodoro \(focusNumber) terminado", "Descanse \(n.current.minutes) minutos. Se lo ganó.")
        case .shortBreak, .longBreak: return ("Se acabó el descanso", "Sigue el pomodoro \(n.focusNumber)\(what).")
        }
    }
}

/// Lo que dice Diego sobre el pomodoro y lo que Jarvis contesta.
public enum PomodoroTalk {
    public enum Command: Equatable { case start(task: String?, minutes: Int?), stop, status }

    private static let startWords: Set<String> = [
        "empieza", "empezar", "empecemos", "empiezo", "inicia", "iniciar", "iniciemos", "arranca", "arrancar", "arranquemos",
        "comienza", "comenzar", "comencemos", "pon", "poner", "ponme", "activa", "activar", "hagamos", "hacer", "haz",
        "vamos", "quiero", "dale", "lanza", "prende", "necesito", "ayudame",
    ]
    private static let stopPhrases = [
        " para el pomodoro", " para mi pomodoro", " parar el pomodoro", " parar mi pomodoro", " deten", " cancela", " cancelar el pomodoro",
        " termina el pomodoro", " terminar el pomodoro", " acaba el pomodoro", " apaga el pomodoro", " no mas pomodoro", " ya no quiero el pomodoro",
    ]
    private static let statusPhrases = [" cuanto falta", " cuanto queda", " como va", " que tiempo", " en que va", " cuanto llevo"]

    /// nil si no habla del pomodoro (o solo pregunta qué es). `titles` = tus tareas pendientes, para saber en cuál trabajas.
    public static func parse(_ text: String, among titles: [String]) -> Command? {
        let words = ProjectBook.words(text)
        guard words.contains(where: { $0.hasPrefix("pomodoro") }) else { return nil }
        let t = " " + words.joined(separator: " ") + " "
        if stopPhrases.contains(where: { t.contains($0 + " ") }) { return .stop }
        if statusPhrases.contains(where: { t.contains($0) }) { return .status }
        let wantsStart = words.contains(where: { startWords.contains($0) }) || t.contains(" pomodoro con ") || t.contains(" pomodoro para ") || t.contains(" pomodoro de ")
        guard wantsStart, !t.contains(" que es ") else { return nil }
        return .start(task: task(in: Set(words), among: titles), minutes: minutes(in: text))
    }

    /// La tarea pendiente que nombra la frase: todas sus palabras importantes (4+ letras), o al menos dos.
    static func task(in words: Set<String>, among titles: [String]) -> String? {
        var best: (title: String, score: Double)?
        for title in titles {
            let important = ProjectBook.words(title).filter { $0.count >= 4 }
            guard !important.isEmpty else { continue }
            let hits = important.filter { words.contains($0) }.count
            guard hits >= min(2, important.count) else { continue }
            let score = Double(hits) / Double(important.count)
            if score >= 0.6, score > (best?.score ?? 0) { best = (title, score) }
        }
        return best?.title
    }

    private static let numberWords: [String: Int] = [
        "un": 1, "uno": 1, "una": 1, "dos": 2, "tres": 3, "cuatro": 4, "cinco": 5, "seis": 6, "siete": 7, "ocho": 8, "nueve": 9,
        "diez": 10, "quince": 15, "veinte": 20, "veinticinco": 25, "treinta": 30, "cuarenta": 40,
        "cincuenta": 50, "sesenta": 60, "noventa": 90,
    ]

    /// Cuánto tiempo dice la frase: «1 hora», «una hora y media», «45 minutos», «media hora», «2 h». nil si no dice (o si es absurdo:
    /// menos de 5 minutos o más de 8 horas). Con `bareIsMinutes`, un número solo («45») cuenta como minutos (es la respuesta a «¿cuánto tiempo?»).
    public static func minutes(in text: String, bareIsMinutes: Bool = false) -> Int? {
        let w = ProjectBook.words(text)
        func number(at i: Int) -> Int? {
            guard i >= 0, i < w.count else { return nil }
            guard let n = Int(w[i]) ?? numberWords[w[i]] else { return nil }
            // «cuarenta y cinco»: decena + «y» + unidad.
            if n < 10, i >= 2, w[i - 1] == "y", let tens = numberWords[w[i - 2]], tens >= 20 { return tens + n }
            return n
        }
        var total: Int?
        for (i, word) in w.enumerated() {
            if ["hora", "horas", "h", "hr", "hrs"].contains(word) {
                // «1.5 horas» llega partido como «1 5 horas»: 1 hora y 5 décimas.
                if i >= 2, let a = Int(w[i - 2]), let b = Int(w[i - 1]), b < 10 { total = a * 60 + b * 6; break }
                var hours = number(at: i - 1)
                if hours == nil, i >= 1, w[i - 1] == "media" { total = 30; break }
                if hours == nil { hours = i == 0 ? 1 : nil }
                guard let h = hours else { continue }
                var m = h * 60
                if i + 2 < w.count, w[i + 1] == "y", w[i + 2] == "media" { m += 30 }
                else if i + 2 < w.count, w[i + 1] == "y", w[i + 2] == "cuarto" { m += 15 }
                else if i + 3 < w.count, w[i + 1] == "y", let extra = Int(w[i + 2]), w[i + 3].hasPrefix("min") { m += extra }
                total = m; break
            }
            if ["minuto", "minutos", "min", "mins"].contains(word), let n = number(at: i - 1) { total = n; break }
        }
        if total == nil, bareIsMinutes, w.count == 1, let n = Int(w[0]) { total = n }
        guard let t = total, (PomodoroPlan.minTotal...PomodoroPlan.maxTotal).contains(t) else { return nil }
        return t
    }

    /// «45 minutos» · «1 hora» · «1 hora y 30 minutos».
    public static func durationText(_ minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        if h == 0 { return "\(m) minutos" }
        let hours = h == 1 ? "1 hora" : "\(h) horas"
        return m == 0 ? hours : "\(hours) y \(m) minutos"
    }

    public static func askTime(task: String?) -> String {
        "¿Cuánto tiempo tiene" + (task.map { " para «\($0)»" } ?? "") + ", señor? Dígame, por ejemplo: «una hora»."
    }

    public static func started(task: String?, minutes: Int, now: Date, calendar: Calendar = .current) -> String {
        let session = PomodoroSession.begin(task: task ?? "", totalMinutes: minutes, now: now)
        let c = calendar.dateComponents([.hour, .minute], from: session.planEnd)
        let at = LifeBook.at((c.hour ?? 0) * 60 + (c.minute ?? 0))
        let n = session.focusTotal
        return "Listo, señor. \(durationText(minutes))" + (task.map { " con «\($0)»" } ?? "") + ": \(n) \(n == 1 ? "pomodoro" : "pomodoros"), termina a las \(at). Le aviso en cada cambio."
    }

    public static func isCancel(_ text: String) -> Bool {
        let w = Set(ProjectBook.words(text))
        return !w.isDisjoint(with: ["no", "cancela", "cancelar", "olvidalo", "olvida", "nada", "despues"])
    }

    public static let cancelled = "Entendido, señor. No inicio el pomodoro."
    public static let stopped = "Pomodoro detenido, señor."
    public static let none = "No hay un pomodoro en marcha, señor."

    public static func status(_ s: PomodoroSession?, now: Date) -> String {
        guard let s else { return none }
        let what = s.task.isEmpty ? "" : " en «\(s.task)»"
        return "\(s.phase.name)\(what): faltan \(PomodoroSession.clock(s.remaining(now: now))), señor."
    }
}
