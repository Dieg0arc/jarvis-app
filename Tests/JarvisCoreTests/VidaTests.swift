import Foundation
import Testing
@testable import JarvisCore

/// Tu libreta real (los mismos datos que vida.json), para probar con el calendario de esta semana.
private let libreta = LifeBook(
    subscriptions: [
        .init(name: "iCloud", amount: 12900, day: 21), .init(name: "Crunchyroll", amount: 16900, day: 25),
        .init(name: "Claude", amount: 20, currency: "USD", day: 25), .init(name: "Spotify", amount: 24500, day: 1),
        .init(name: "SmartFit", amount: 120000, day: 1), .init(name: "Amazon Prime", amount: 24900, day: 12),
    ],
    subjects: ["Gestión de Proyectos de Software", "Inglés", "Electiva I", "Electiva II", "Ética", "Investigación disciplinar"],
    classes: [
        .init(name: "Gestión de Proyectos de Software", dayCode: "lun", start: "17:30", end: "19:30"),
        .init(name: "Inglés", dayCode: "mar", start: "18:00", end: "20:00"),
        .init(name: "Electiva I", dayCode: "mie", start: "13:00", end: "15:00"),
        .init(name: "Ética", dayCode: "mie", start: "18:00", end: "20:00"),
        .init(name: "Investigación disciplinar", dayCode: "jue", start: "12:00", end: "15:30"),
    ],
    gym: [.init(name: "Pechito", dayCode: "lun", start: "14:00", end: "16:00"),
          .init(name: "Patica", dayCode: "mie", start: "20:00", end: "22:00")])

@Suite("Libreta: cobros")
struct CobrosTests {
    @Test("avisa dos días antes y el mismo día, y ningún otro")
    func diasDeAviso() {
        // iCloud se cobra el 21
        #expect(libreta.billingAlert(now: fecha(2026, 11, 19, 9))?.contains("En 2 días se cobra iCloud ($12.900)") == true)
        #expect(libreta.billingAlert(now: fecha(2026, 11, 21, 9))?.contains("Hoy se cobra iCloud ($12.900)") == true)
        for d in [16, 17, 18, 20, 22] { #expect(libreta.billingAlert(now: fecha(2026, 11, d, 9)) == nil, "el \(d) no hay aviso") }
    }

    @Test("dos cobros el mismo día se dicen juntos, con dólares")
    func juntos() {
        let a = libreta.billingAlert(now: fecha(2026, 11, 25, 9)) ?? ""
        #expect(a.contains("Hoy se cobran") && a.contains("Claude (20 dólares)") && a.contains("Crunchyroll ($16.900)"))
        #expect(a.contains("Deje saldo en la tarjeta"))
    }

    @Test("el aviso del día 1 llega el 29 de noviembre (cruza el mes)")
    func cruzaMes() {
        let a = libreta.billingAlert(now: fecha(2026, 11, 29, 9)) ?? ""
        #expect(a.contains("En 2 días se cobran") && a.contains("Spotify") && a.contains("SmartFit ($120.000)"))
    }

    @Test("un día 31 en un mes corto se cobra el último día")
    func mesCorto() {
        let l = LifeBook(subscriptions: [.init(name: "X", amount: 1000, day: 31)])
        #expect(l.charges(now: fecha(2027, 2, 10)).first?.daysUntil == 18)   // 28 de febrero
    }

    @Test("la lista completa, con total en pesos y en dólares")
    func lista() {
        let s = libreta.chargesText(now: fecha(2026, 11, 16))
        #expect(s.hasPrefix("Tiene 6 suscripciones"))
        #expect(s.contains("• iCloud: $12.900, el 21 de noviembre (en 5 días)"))
        #expect(s.contains("En total: $199.200 y 20 dólares al mes."))
    }

    @Test("un recordatorio de suscripción es un cobro, no una tarea («Crunchy» = Crunchyroll)")
    func noEsTarea() {
        for t in ["Crunchy", "Spotify", "Claude", "iCloud", "SmartFit", "Amazon Prime", "  spotify ", "ICLOUD"] {
            #expect(libreta.isSubscription(title: t), "«\(t)» debía ser un cobro")
        }
        for t in ["Llamar al banco", "Claude revisar el informe de la clase", "Pagar la luz", "Comprar café", ""] {
            #expect(!libreta.isSubscription(title: t), "«\(t)» es una tarea de verdad")
        }
    }

    @Test("si Moodle, Q10 o GitHub ya están abiertos, no se abren otra vez y el aviso lo dice")
    func yaAbiertas() {
        let tabs = ["https://virtual.unihumboldt.edu.co/course/view.php?id=7", "https://www.github.com/Dieg0arc/jarvis-app", "about:blank", ""]
        #expect(TabMatch.isAlreadyOpen("https://virtual.unihumboldt.edu.co/my/co", tabs: tabs))   // otro curso del mismo Moodle
        #expect(TabMatch.isAlreadyOpen("https://github.com/Dieg0arc", tabs: tabs))                // «www.» no cuenta
        #expect(!TabMatch.isAlreadyOpen("https://site6.q10.com/", tabs: tabs))
        #expect(!TabMatch.isAlreadyOpen("https://site6.q10.com/", tabs: []))
        #expect(!TabMatch.isAlreadyOpen("no es una web", tabs: tabs))
        #expect(TabMatch.parseTabList("https://a.com\n\n  https://b.com  \n") == ["https://a.com", "https://b.com"])

        #expect(LifeBook.openingText(alreadyOpen: []) == "Le abro Moodle, Q10 y GitHub.")
        #expect(LifeBook.openingText(alreadyOpen: ["Moodle", "Q10", "GitHub"]) == "Ya tiene Moodle, Q10 y GitHub abiertos.")
        #expect(LifeBook.openingText(alreadyOpen: ["Moodle", "GitHub"]) == "Le abro Q10; ya tenía abiertos Moodle y GitHub.")
        #expect(LifeBook.openingText(alreadyOpen: ["Q10"]) == "Le abro Moodle y GitHub; ya tenía abierto Q10.")
    }

    @Test("avisos del Mac: clase 10 min antes, corte, cobros y tareas, cada uno a su hora")
    func avisosDelMac() {
        let ahora = fecha(2026, 11, 29, 8)   // domingo 8 am
        let dinero = DineroBook(tarjeta: CardSummary(deuda: 0, corteDia: 29, corteMes: 11), corte: CorteRecordatorio(dia: 29, avisoDias: 2))
        let tareas = [TaskItem(title: "Entrega Power Bi", due: fecha(2026, 11, 30, 12), high: false, done: false, rid: "t1"),
                      TaskItem(title: "Comprar shampoo", due: fecha(2026, 12, 2, 0), high: false, done: false, rid: "t2"),
                      TaskItem(title: "Ya hecha", due: fecha(2026, 12, 1, 10), high: false, done: true, rid: "t3"),
                      TaskItem(title: "Sin fecha", high: false, done: false, rid: "t4")]
        let plan = NotificationPlan.build(now: ahora, life: libreta, dinero: dinero, gastos: [], tasks: tareas)
        func aviso(_ id: String) -> PlannedNotice? { plan.first { $0.id == id } }

        #expect(aviso("clase-20261130-Gestión de Proyectos de Software-17:30")?.fire == fecha(2026, 11, 30, 17, 20))
        #expect(aviso("clase-20261130-Gestión de Proyectos de Software-17:30")?.title == "Clase en 10 minutos")
        #expect(aviso("tarjeta-20261129-0")?.fire == fecha(2026, 11, 29, 9) && aviso("tarjeta-20261129-0")?.title == "Hoy corta su tarjeta")
        #expect(aviso("tarjeta-20261129-2") == nil, "el aviso de hace 2 días ya pasó")
        #expect(aviso("cobro-Spotify-20261201-2")?.fire == fecha(2026, 11, 29, 9))
        #expect(aviso("cobro-Spotify-20261201-0")?.fire == fecha(2026, 12, 1, 9))
        #expect(aviso("tarea-t1")?.fire == fecha(2026, 11, 30, 12))
        #expect(aviso("tarea-t2")?.fire == fecha(2026, 12, 2, 9), "una tarea solo con día avisa a las 9 am")
        #expect(aviso("tarea-t3") == nil && aviso("tarea-t4") == nil, "ni la hecha ni la que no tiene fecha")
        #expect(plan.allSatisfy { $0.fire > ahora } && zip(plan, plan.dropFirst()).allSatisfy { $0.fire <= $1.fire }, "ordenados por hora")
        #expect(Set(plan.map(\.id)).count == plan.count, "ningún aviso repetido")
        #expect(plan.count <= NotificationPlan.maxPending)

        // Si ya pagaste Spotify, no avisa de su cobro; el de SmartFit (sin pagar) sigue.
        let pagado = [Gasto(fecha: fecha(2026, 11, 28, 10), monto: 24500, categoria: "Suscripciones", nota: "Spotify")]
        let sinSpotify = NotificationPlan.build(now: ahora, life: libreta, dinero: dinero, gastos: pagado, tasks: [])
        #expect(!sinSpotify.contains { $0.id.hasPrefix("cobro-Spotify") } && sinSpotify.contains { $0.id.hasPrefix("cobro-SmartFit") })
        // Sin datos no hay avisos (ni se rompe).
        #expect(NotificationPlan.build(now: ahora, life: nil, dinero: nil, gastos: [], tasks: []).isEmpty)
    }

    @Test("el recordatorio de la tarjeta de crédito es un cobro, no una tarea")
    func tarjetaNoEsTarea() {
        for t in ["Tarjeta Credito", "tarjeta de crédito", "Pagar tarjeta de credito", "  TARJETA CRÉDITO "] {
            #expect(LifeBook.isCardCharge(title: t), "«\(t)» debía ser un cobro")
        }
        for t in ["Llamar al banco", "Comprar tarjeta de regalo", "Tarjeta de cumpleaños", ""] {
            #expect(!LifeBook.isCardCharge(title: t), "«\(t)» es una tarea de verdad")
        }
    }

    @Test("dinero con puntos de miles")
    func dinero() {
        #expect(LifeBook.money(120000, "COP") == "$120.000" && LifeBook.money(900, "COP") == "$900")
        #expect(LifeBook.money(20, "USD") == "20 dólares")
    }
}

@Suite("Libreta: clases y gimnasio")
struct ClasesTests {
    // lunes 16 de noviembre de 2026
    @Test("la clase de ahora: desde 10 minutos antes hasta que termina")
    func claseActual() {
        #expect(libreta.currentClass(now: fecha(2026, 11, 16, 17, 19)) == nil)
        #expect(libreta.currentClass(now: fecha(2026, 11, 16, 17, 20))?.name == "Gestión de Proyectos de Software")
        #expect(libreta.currentClass(now: fecha(2026, 11, 16, 19, 29))?.name == "Gestión de Proyectos de Software")
        #expect(libreta.currentClass(now: fecha(2026, 11, 16, 19, 30)) == nil)
        #expect(libreta.currentClass(now: fecha(2026, 11, 17, 17, 49)) == nil)
        #expect(libreta.currentClass(now: fecha(2026, 11, 17, 17, 50))?.name == "Inglés")
        #expect(libreta.currentClass(now: fecha(2026, 11, 16, 10, 0)) == nil)
    }

    @Test("el aviso de clase, antes y durante")
    func aviso() {
        let g = libreta.classes[0]
        #expect(libreta.classNotice(g, now: fecha(2026, 11, 16, 17, 25)).contains("empieza a las 5:30 pm"))
        #expect(libreta.classNotice(g, now: fecha(2026, 11, 16, 18, 0)).contains("Está en clase de «Gestión de Proyectos de Software» (5:30 a 7:30 pm)"))
    }

    @Test("horas en lenguaje normal")
    func horas() {
        #expect(LifeBook.range(.init(name: "x", dayCode: "mie", start: "13:00", end: "15:00")) == "1 a 3 pm")
        #expect(LifeBook.range(.init(name: "x", dayCode: "vie", start: "11:30", end: "13:00")) == "11:30 am a 1 pm")
        #expect(LifeBook.range(.init(name: "x", dayCode: "jue", start: "12:00", end: "15:30")) == "12 a 3:30 pm")
    }

    @Test("al abrir: cobros + clases + gimnasio de hoy, y nada si no hay nada")
    func apertura() {
        let lunes = libreta.opening(now: fecha(2026, 11, 16, 9)) ?? ""
        #expect(lunes.contains("Hoy tiene clase: Gestión de Proyectos de Software de 5:30 a 7:30 pm") && lunes.contains("Gimnasio de hoy: Pechito de 2 a 4 pm"))
        #expect(libreta.opening(now: fecha(2026, 11, 21, 9))?.contains("Hoy se cobra iCloud") == true)   // sábado: solo cobro
        #expect(libreta.opening(now: fecha(2026, 11, 22, 9)) == nil)                                      // domingo sin nada
    }

    @Test("lee vida.json (nombres en español) y por defecto abre la universidad sola")
    func decodifica() throws {
        let json = #"{"suscripciones":[{"nombre":"A","valor":1000,"moneda":"COP","dia":3}],"clases":[{"nombre":"Ética","dia":"mie","inicio":"18:00","fin":"20:00"}]}"#
        let l = try #require(LifeBook.decode(Data(json.utf8)))
        #expect(l.autoUniversity && l.subscriptions.count == 1 && l.classes.first?.weekday == 4 && l.gym.isEmpty)
        #expect(LifeBook.decode(Data("no es json".utf8)) == nil)
    }
}

@Suite("Libreta: lo que contesta")
struct RespuestasVidaTests {
    let lunes = fecha(2026, 11, 16, 9)
    func r(_ q: String) -> String { LifeAnswers.answer(q, now: lunes, book: libreta) ?? "(nada)" }

    @Test("suscripciones y cuándo se pagan")
    func suscripciones() {
        for q in ["¿qué suscripciones tengo?", "cuándo las pago", "cuánto pago al mes", "mis cobros"] {
            #expect(r(q).contains("Tiene 6 suscripciones"), "«\(q)»")
        }
        #expect(r("cuándo pago smartfit").contains("SmartFit"))   // es de cobros, no de gimnasio
    }

    @Test("materias de hoy, mañana, un día y la semana")
    func materias() {
        #expect(r("¿qué materias tengo hoy?") == "Hoy tiene: Gestión de Proyectos de Software de 5:30 a 7:30 pm, señor.")
        #expect(r("qué materias tengo mañana") == "Mañana tiene: Inglés de 6 a 8 pm, señor.")
        #expect(r("a qué hora tengo clase el miércoles").contains("Electiva I de 1 a 3 pm y Ética de 6 a 8 pm"))
        let semana = r("qué materias tengo esta semana")
        #expect(semana.contains("• Hoy:") && semana.contains("• Mañana:") && semana.contains("• El jueves: Investigación disciplinar de 12 a 3:30 pm"))
        #expect(r("mi horario").hasPrefix("Hoy tiene"))
    }

    @Test("gimnasio")
    func gimnasio() {
        #expect(r("qué me toca en el gym hoy") == "Hoy le toca: Pechito de 2 a 4 pm, señor.")
        #expect(r("qué toca en el gimnasio el miércoles").contains("Patica de 8 a 10 pm"))
        #expect(r("y el gym mañana") == "Mañana no tiene gimnasio, señor.")
    }

    @Test("lo que no es de la libreta no se toca")
    func otros() {
        for q in ["hola", "qué tareas tengo", "cuéntame un chiste", "¿qué hora es?"] { #expect(LifeAnswers.answer(q, now: lunes, book: libreta) == nil, "«\(q)»") }
    }
}

@Suite("Universidad por voz o por chat")
struct UniversidadRouterTests {
    func ruta(_ q: String) -> Router.Route { Router.decide(q) }

    @Test("«ejecuta universidad» abre Moodle, Q10 y GitHub")
    func ejecuta() {
        for q in ["jarvis ejecuta universidad", "ejecuta universidad", "abre la universidad", "empecemos con la universidad", "abre la uni",
                  "empecé mi clase de investigación", "inicia la clase"] {
            guard case .ultron(let l, _) = ruta(q) else { Issue.record("«\(q)» debía abrir la universidad, salió \(ruta(q))"); continue }
            #expect(l == [.moodle, .q10, .github], "«\(q)»")
        }
    }

    @Test("Moodle y Q10 por separado")
    func separados() {
        guard case .ultron(let m, _) = ruta("abre moodle"), case .ultron(let q, _) = ruta("abre q10") else { Issue.record("no abrió"); return }
        #expect(m == [.moodle] && q == [.q10])
    }

    @Test("hablar de clase no abre nada")
    func hablarNoAbre() {
        for q in ["tengo clase mañana", "la clase de hoy estuvo larga", "qué clase tengo hoy"] {
            if case .ultron = ruta(q) { Issue.record("«\(q)» no debía abrir nada") }
        }
    }
}

@Suite("El calendario manda (solo tus materias son clases)")
struct CalendarioMandaTests {
    let lunes = fecha(2026, 11, 16, 1, 26)
    func ev(_ t: String, _ d: Int, _ h: Int, _ m: Int, _ h2: Int, _ m2: Int, allDay: Bool = false) -> CalEvent {
        CalEvent(id: "\(t)\(d)\(h)", title: t, start: fecha(2026, 11, d, h, m), end: fecha(2026, 11, d, h2, m2), allDay: allDay, calendar: "Personal")
    }
    var eventos: [CalEvent] {[
        ev("Ética", 16, 1, 25, 3, 0),                       // la clase de prueba de Diego, a la 1:25 am
        ev("Electiva II", 16, 12, 30, 14, 0), ev("Electiva I", 18, 13, 0, 15, 0),
        ev("Gym - Pechito", 16, 14, 0, 16, 0), ev("Desconexión", 16, 22, 45, 23, 0),
        ev("Independencia de Cartagena", 16, 0, 0, 23, 59, allDay: true), ev("Comienzo", 16, 6, 45, 7, 0),
    ]}

    @Test("solo tus materias son clases; gym es gimnasio; lo demás es otra cosa")
    func clasificacion() {
        let v = libreta.withCalendar(eventos, now: lunes)
        #expect(v.classes.map(\.name).sorted() == ["Electiva I", "Electiva II", "Ética"])
        #expect(v.gym.map(\.name) == ["Gym - Pechito"])
        #expect(!v.classes.contains { $0.name == "Desconexión" || $0.name == "Comienzo" })
    }

    @Test("«Electiva II» no se confunde con «Electiva I», y «Ética - parcial» sí es Ética")
    func nombres() {
        #expect(libreta.isSubject("Electiva I") && libreta.isSubject("electiva ii") && libreta.isSubject("ETICA") && libreta.isSubject("Ética - parcial"))
        #expect(!libreta.isSubject("Electiva III") && !libreta.isSubject("Gym - Pechito"))
        #expect(LifeBook.isGym("Gym - Espaldiña") && LifeBook.isGym("gimnasio") && !LifeBook.isGym("Gymkhana"))
    }

    @Test("la clase que creas a la 1:25 am la reconoce a la 1:26 (el caso real)")
    func claseDePrueba() {
        let v = libreta.withCalendar(eventos, now: lunes)
        #expect(v.currentClass(now: lunes)?.name == "Ética")
        #expect(v.classNotice(v.currentClass(now: lunes)!, now: lunes).contains("Está en clase de «Ética» (1:25 a 3 am)"))
    }

    @Test("lo del calendario reemplaza lo de vida.json (la Electiva II del lunes, que la libreta no tenía)")
    func reemplaza() {
        let v = libreta.withCalendar(eventos, now: lunes)
        #expect(LifeAnswers.answer("qué materias tengo hoy", now: lunes, book: v)?.contains("Electiva II de 12:30 a 2 pm") == true)
        #expect(LifeAnswers.answer("qué materias tengo el miércoles", now: lunes, book: v)?.contains("Electiva I de 1 a 3 pm") == true)
        #expect(LifeAnswers.answer("qué me toca en el gym hoy", now: lunes, book: v) == "Hoy le toca: Gym - Pechito de 2 a 4 pm, señor.")
    }

    @Test("si el calendario no trae nada, se queda con vida.json")
    func respaldo() {
        #expect(libreta.withCalendar([], now: lunes) == libreta)
    }

    @Test("un evento que cruza la medianoche no inventa una hora de fin rara")
    func medianoche() {
        let e = CalEvent(id: "x", title: "Ética", start: fecha(2026, 11, 16, 23, 0), end: fecha(2026, 11, 17, 1, 0), allDay: false, calendar: "P")
        #expect(libreta.withCalendar([e], now: lunes).classes.first?.end == "23:59")
    }
}

@Suite("«¿Estoy en clase?» responde sí o no")
struct EstoyEnClaseTests {
    func r(_ q: String, _ d: Date) -> String { LifeAnswers.answer(q, now: d, book: libreta) ?? "(nada)" }

    @Test("sí, con la clase y cómo abrir la universidad")
    func si() {
        let s = r("estoy en clase?", fecha(2026, 11, 16, 18, 0))
        #expect(s.hasPrefix("Sí, señor: está en clase de «Gestión de Proyectos de Software» (5:30 a 7:30 pm)") && s.contains("ejecuta universidad"))
    }

    @Test("todavía no, si falta poco")
    func faltaPoco() {
        #expect(r("estoy en clase", fecha(2026, 11, 16, 17, 25)).contains("Todavía no, señor, pero su clase «Gestión de Proyectos de Software» empieza a las 5:30 pm"))
    }

    @Test("no, y cuál es la próxima")
    func no() {
        #expect(r("estoy en clase?", fecha(2026, 11, 16, 10, 0)) == "No, señor. Su próxima clase es «Gestión de Proyectos de Software»: hoy a las 5:30 pm.")
        #expect(r("cuál es mi próxima clase", fecha(2026, 11, 17, 20, 30)) == "No, señor. Su próxima clase es «Electiva I»: mañana a la 1 pm.")
        #expect(r("qué clase sigue", fecha(2026, 11, 19, 21, 0)).contains("el lunes a las 5:30 pm") )
    }

    @Test("la lista del día sigue funcionando")
    func lista() {
        #expect(r("qué clases tengo hoy", fecha(2026, 11, 16, 10, 0)).hasPrefix("Hoy tiene:"))
    }
}
