import Foundation
import JarvisCore

extension AppModel {
    /// ¿Estamos en una prueba o captura? Entonces no se abre nada ni se avisa por su cuenta.
    private var quietRun: Bool {
        let e = ProcessInfo.processInfo.environment
        return e["JARVIS_SELFTEST"] != nil || e["JARVIS_SNAPSHOT"] != nil
    }

    /// La libreta con tus clases y tu gimnasio sacados del CALENDARIO (lo que cambies ahí, Jarvis lo sabe).
    /// Si el calendario no se puede leer, se usa lo anotado en vida.json.
    var liveLife: LifeBook? {
        guard let book = life else { return nil }
        guard calendar.access == .granted else { return book }
        return book.withCalendar(calendar.week, now: Clock.now)
    }

    /// Cada vez que abres Jarvis: tus cobros de hoy y de dentro de 2 días, y tus clases y gimnasio de hoy.
    /// Todo va POR CHAT (nunca en voz). El chat empieza vacío cada vez que abres la app, así que se escribe en cada apertura.
    func lifeOnOpen() {
        guard !quietRun else { return }
        if let book = liveLife, let note = book.opening(now: Clock.now) { chat.append(ChatMessage(role: .assistant, text: note)) }
        postCardCutNotice(force: true)
    }

    /// El corte de tu tarjeta: desde 2 días antes (o los que dijiste) y hasta el día del corte, Jarvis te recuerda que tienes que pagar.
    /// Va por chat, una vez al día (y siempre al abrir la app). Se repite todos los meses.
    func postCardCutNotice(force: Bool = false) {
        guard !quietRun, let note = dinero.book.cutNotice(now: Clock.now) else { return }
        let key = "lastCardCutNotice"
        let today = dayKey(Clock.now)
        if !force, UserDefaults.standard.string(forKey: key) == today { return }
        UserDefaults.standard.set(today, forKey: key)
        chat.append(ChatMessage(role: .assistant, text: note))
    }

    /// Cada minuto mira si estás en clase (o a punto). Si sí, lo dice por chat y abre Moodle, Q10 y GitHub, UNA vez por clase.
    /// Se apaga poniendo "universidad_automatica": false en vida.json. Con «ejecuta universidad» se abren siempre.
    func watchClasses() async {
        guard !quietRun else { return }
        while !Task.isCancelled {
            await calendar.load()          // cada minuto, para ver enseguida una clase que acabas de crear o mover
            checkClass()
            postCardCutNotice()            // el corte de la tarjeta: una vez al día, desde 2 días antes
            try? await Task.sleep(nanoseconds: 60_000_000_000)
        }
    }

    func checkClass() {
        guard let book = liveLife, book.autoUniversity else { return }
        let now = Clock.now
        guard let slot = book.currentClass(now: now) else { return }
        let key = "lastUniversityOpen"
        let mark = "\(dayKey(now))|\(slot.name)|\(slot.start)"
        guard UserDefaults.standard.string(forKey: key) != mark else { return }
        UserDefaults.standard.set(mark, forKey: key)
        chat.append(ChatMessage(role: .assistant, text: book.classNotice(slot, now: now)))
        let links = RoutineConfig.load()
        for l in RoutineLink.university where !links.open(l) {
            voice.flash("No pude abrir «\(l.rawValue)»: revisa routine.json en openjarvis-local.")
        }
    }
}
