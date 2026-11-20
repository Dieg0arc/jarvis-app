import Foundation
import JarvisCore

/// JARVIS_SELFTEST=capturas JARVIS_CAPTURAS=a.png:b.png JARVIS_GASTOS_FILE=/tmp/g.json JARVIS_DINERO_FILE=/tmp/d.json
/// El flujo completo con capturas REALES: arrastrar → leer (OCR del Mac) → tarjetas → (nada escrito) → Confirmar → archivos →
/// preguntas. Se niega a tocar tus archivos reales (exige las dos rutas de prueba).
@MainActor
enum CapturasTest {
    static func run() async {
        let env = ProcessInfo.processInfo.environment
        guard let g = env["JARVIS_GASTOS_FILE"], let d = env["JARVIS_DINERO_FILE"], !g.contains("openjarvis-local"), !d.contains("openjarvis-local") else {
            print("Faltan las rutas de prueba JARVIS_GASTOS_FILE / JARVIS_DINERO_FILE (fuera de openjarvis-local).")
            return
        }
        try? FileManager.default.removeItem(atPath: g)
        try? FileManager.default.removeItem(atPath: d)
        let check = SondaTest.check
        let m = AppModel()
        // JARVIS_DISPONIBLE=1: el flujo de las tres cajitas hablando: cuánto hay en «Mes», cuándo cobra, la tarjeta, un gasto, y «cuánto puedo gastar».
        if env["JARVIS_DISPONIBLE"] != nil {
            func decir(_ frase: String) -> String {
                let n = m.chat.count
                m.input = frase
                m.sendMessage(byVoice: false)
                return m.chat.dropFirst(n + 1).last?.text ?? ""
            }
            print("== Hablarle de la plata: Mes, cobro, tarjeta, un gasto y «cuánto puedo gastar» ==")
            var r = decir("cuánto puedo gastar hoy")
            print("   Jarvis: \(r)")
            check(r.contains("Todavía no sé cuánto tiene en su cajita de Mes"), "sin datos pide la cajita de Mes")
            r = decir("en la cajita de mes tengo 720 mil")
            print("   Jarvis: \(r)")
            check(r.hasPrefix("Listo, señor. En «Mes» tiene $720.000") && r.contains("Dígame qué día cobra"), "guarda Mes y pide el día de cobro")
            r = decir("me pagan el 28")
            print("   Jarvis: \(r)")
            check(r.contains("Su fecha de cobro es el 28") && r.contains("hoy puede gastar máximo") || r.contains("hoy es su día de cobro"), "guarda el cobro y dice cuánto por día")
            for msg in ["mi tarjeta: deuda $473.670; cupo $1.454.330; corte 28 nov"] { m.input = msg; m.sendMessage(byVoice: false) }
            if let c = m.chat.last(where: { $0.proposal?.kind == .card }) { m.confirm(c) }
            try? await Task.sleep(nanoseconds: 300_000_000)
            r = decir("¿cuánto tengo disponible para gastarme?")
            print("   Jarvis: \(r)")
            check(r.contains("$246.330") && r.contains("$473.670 que debe en la tarjeta") && r.contains("$720.000 de la cajita Mes"), "720.000 − 473.670 = $246.330 disponibles")
            try? await Task.sleep(nanoseconds: 1_100_000_000)          // el gasto tiene que ser DESPUÉS de actualizar
            m.input = "gasté 30 mil en almuerzo"; m.sendMessage(byVoice: false)
            if let c = m.chat.last(where: { $0.proposal?.kind == .expense }) { m.confirm(c) }
            try? await Task.sleep(nanoseconds: 300_000_000)
            if case .done(let t)? = m.chat.last(where: { $0.proposal?.kind == .expense })?.proposal?.status {
                print("   Tarjeta: \(t)")
                check(t.contains("Le quedan $216.330"), "al anotar el gasto dice cuánto le queda: 246.330 − 30.000")
            } else { check(false, "el gasto quedó anotado") }
            r = decir("¿puedo gastar 500 mil?")
            print("   Jarvis: \(r)")
            check(r.hasPrefix("No le conviene"), "no le alcanza para 500 mil")
            r = decir("puedo gastar 100 mil")
            print("   Jarvis: \(r)")
            check(r.hasPrefix("Sí, señor: le quedarían $116.330"), "para 100 mil sí: 216.330 − 100.000")
            check(abs((m.disponible?.disponible ?? 0) - 216_330) < 1, "el panel de Gastos mostraría \(m.disponible?.disponible ?? 0) disponibles")

            print("\n== Tu captura: pregunta, Jarvis pide el día de cobro, y «El 28» es la respuesta (antes se iba al modelo) ==")
            try? FileManager.default.removeItem(atPath: d)
            let m3 = AppModel()
            func dec3(_ frase: String) -> String {
                let n = m3.chat.count
                m3.input = frase
                m3.sendMessage(byVoice: false)
                return m3.chat.dropFirst(n + 1).last?.text ?? ""
            }
            _ = dec3("en la cajita de mes tengo 720.525")
            m3.input = "mi tarjeta: deuda $473.670"; m3.sendMessage(byVoice: false)
            if let c = m3.chat.last(where: { $0.proposal?.kind == .card }) { m3.confirm(c) }
            try? await Task.sleep(nanoseconds: 300_000_000)
            // El cobro lo borramos para repetir tu situación: ya tenía Mes y tarjeta, pero no el día de cobro.
            let antes = dec3("Dime cuánta plata tengo disponible para el mes")
            print("   Jarvis: \(antes)")
            let alguno = m3.dinero.book.cobroDia != nil
            check(antes.contains("Dígame qué día cobra") || alguno, "pide el día de cobro")
            if !alguno {
                let despues = dec3("El 28")
                print("   Jarvis: \(despues)")
                check(m3.dinero.book.cobroDia == 28 && despues.contains("Su fecha de cobro es el 28") && despues.contains("máximo"), "«El 28» quedó como el día de cobro y dice cuánto por día (no se inventa nada)")
                check(!despues.contains("$473.670 disponibles"), "no repite el error de mezclar la deuda con lo disponible")
            }
            print(SondaTest.bad == 0 ? "\nTODO BIEN" : "\nMAL: \(SondaTest.bad) comprobación(es) fallaron")
            return
        }
        // JARVIS_CORTE=1: las frases de Diego sobre el corte de la tarjeta, escritas en el chat: se guarda SOLO (es una orden suya).
        if env["JARVIS_CORTE"] != nil {
            print("== «Mi fecha de corte es el 28… avísame dos días antes» → Jarvis lo guarda solo ==")
            func decir(_ frase: String) -> String {
                let n = m.chat.count
                m.input = frase
                m.sendMessage(byVoice: false)
                return m.chat.dropFirst(n + 1).last?.text ?? ""
            }
            var r = decir("Que mi fecha de corte de la tarjeta de crédito es el 28 de noviembre entonces necesito que lo tengas en tu registro para poder avisarme dos días antes de esa fecha que tengo que pagar mi tarjeta de crédito")
            print("   Jarvis: \(r)")
            check(r.hasPrefix("Listo, señor") && r.contains("28 de cada mes") && r.contains("2 días antes") && r.contains("Se repite todos los meses"), "lo entendió y lo cuenta")
            check(m.dinero.book.corte == CorteRecordatorio(dia: 28, avisoDias: 2), "quedó guardado: \(String(describing: m.dinero.book.corte))")
            check(FileManager.default.fileExists(atPath: d), "dinero.json existe (sin tarjeta ni clic: lo ordenó él)")
            r = decir("Por eso ya vine necesito que sea como un recordatorio así como los que ya tenemos estipulados como el de iCloud y eso necesito que lo establezcas también para esa tarjeta de crédito")
            print("   Jarvis: \(r)")
            check(r.hasPrefix("Listo, señor") && !r.contains("no puedo"), "la segunda frase también: activa el recordatorio, no dice «no puedo»")
            m.dinero.book.corte.map { _ in () }
            let cal = Calendar.current
            let dia26 = cal.date(from: DateComponents(year: 2026, month: 11, day: 26))!
            print("   El 26 de nov le diría: \(m.dinero.book.cutNotice(now: dia26) ?? "(nada)")")
            check(m.dinero.book.cutNotice(now: dia26) != nil && m.dinero.book.cutNotice(now: cal.date(from: DateComponents(year: 2026, month: 11, day: 24))!) == nil, "avisa el 26, no el 24")
            r = decir("cuándo corta mi tarjeta")
            print("   «cuándo corta mi tarjeta» → \(r)")
            check(r.contains("corta el 28"), "responde cuándo corta")
            print("\n== Sin día guardado: pregunta y el «el 28» siguiente es la respuesta ==")
            try? FileManager.default.removeItem(atPath: d)
            let m2 = AppModel()
            m2.input = "quiero un recordatorio de la tarjeta de crédito"; m2.sendMessage(byVoice: false)
            let q = m2.chat.last?.text ?? ""
            print("   Jarvis: \(q)")
            check(q.contains("¿Qué día"), "pregunta qué día corta")
            m2.input = "el 15"; m2.sendMessage(byVoice: false)
            check(m2.dinero.book.corte?.dia == 15, "«el 15» quedó como el día de corte: \(String(describing: m2.dinero.book.corte))")
            print(SondaTest.bad == 0 ? "\nTODO BIEN" : "\nMAL: \(SondaTest.bad) comprobación(es) fallaron")
            return
        }
        // JARVIS_TEXTOS=/ruta/mensajes.txt: los mismos pasos, pero ESCRIBIENDO los mensajes (uno por renglón) en el chat.
        if let textos = env["JARVIS_TEXTOS"], let raw = try? String(contentsOfFile: textos, encoding: .utf8) {
            print("== Escribir los mensajes en el chat (sin imágenes) ==")
            for line in raw.split(separator: "\n").map(String.init) where !line.trimmingCharacters(in: .whitespaces).isEmpty {
                m.input = line
                m.sendMessage(byVoice: false)
            }
            try? await Task.sleep(nanoseconds: 800_000_000)
            let tarjetas = m.chat.compactMap { $0.proposal }
            for t in tarjetas { print("\n  [\(t.headline)]"); for l in t.lines { print("   · \(l)") } }
            check(tarjetas.map(\.kind) == [.importExpenses, .savings, .card], "salieron las 3 tarjetas: \(tarjetas.map(\.kind))")
            check(tarjetas.first?.imports.reduce(0, { $0 + $1.amount }) == 473_670, "las compras suman \(tarjetas.first?.imports.reduce(0, { $0 + $1.amount }) ?? 0) (la deuda es 473.670)")
            check(!FileManager.default.fileExists(atPath: g) && !FileManager.default.fileExists(atPath: d), "sin confirmar NO se escribió nada")
            for msg in m.chat where msg.proposal != nil { m.confirm(msg) }
            try? await Task.sleep(nanoseconds: 400_000_000)
            check(m.gastos.book.gastos.count == tarjetas.first?.imports.count && abs(m.dinero.book.ahorrado - 920_770.40) < 0.5 && m.dinero.book.tarjeta?.deuda == 473_670,
                  "al confirmar quedó todo: \(m.gastos.book.gastos.count) compras, ahorro \(m.dinero.book.ahorrado), deuda \(m.dinero.book.tarjeta?.deuda ?? 0)")
            let a = DineroAnswers.answer("cuánto tengo en general", book: m.dinero.book, now: Clock.now)
            print("   «cuánto tengo en general» → \(a ?? "(nada)")")
            check(a != nil, "responde lo de siempre")
            print(SondaTest.bad == 0 ? "\nTODO BIEN" : "\nMAL: \(SondaTest.bad) comprobación(es) fallaron")
            return
        }
        guard let files = env["JARVIS_CAPTURAS"] else { print("Falta JARVIS_CAPTURAS=a.png:b.png o JARVIS_TEXTOS=/ruta/mensajes.txt"); return }
        let urls = files.split(separator: ":").map { URL(fileURLWithPath: String($0)) }

        print("== Arrastrar \(urls.count) capturas: se leen en el Mac y salen las tarjetas (nada se guarda todavía) ==")
        await m.importCaptures(urls)
        let tarjetas = m.chat.compactMap { $0.proposal }
        for t in tarjetas { print("\n  [\(t.headline)]"); for l in t.lines { print("   · \(l)") } }
        print("")
        let compras = tarjetas.first { $0.kind == .importExpenses }
        let ahorro = tarjetas.first { $0.kind == .savings }
        let deuda = tarjetas.first { $0.kind == .card }
        check(compras != nil && !(compras?.imports.isEmpty ?? true), "salió la tarjeta de compras: \(compras?.imports.count ?? 0) compras")
        check(Set(compras?.imports.map { "\($0.note)|\($0.amount)|\($0.date)" } ?? []).count == compras?.imports.count, "no hay compras repetidas (las capturas se solapan)")
        check(ahorro?.cajitas.count == 3, "salió la tarjeta de ahorro con 3 cajitas: \(ahorro?.cajitas.map { "\($0.name)=\($0.saldo)" } ?? [])")
        check(deuda?.cardSummary != nil, "salió la tarjeta de crédito: \(deuda?.cardSummary.map { "deuda \($0.deuda), cupo \($0.cupo ?? -1), corte \($0.corteDia ?? 0)/\($0.corteMes ?? 0)" } ?? "—")")
        check(!FileManager.default.fileExists(atPath: g) && !FileManager.default.fileExists(atPath: d), "con las tarjetas sin confirmar NO se escribió nada")

        print("\n== Confirmar ==")
        for msg in m.chat where msg.proposal?.kind == .importExpenses || msg.proposal?.kind == .savings || msg.proposal?.kind == .card { m.confirm(msg) }
        try? await Task.sleep(nanoseconds: 400_000_000)
        for msg in m.chat { if case .done(let t)? = msg.proposal?.status { print("   ✓ \(t)") } }
        check(m.gastos.book.gastos.count == (compras?.imports.count ?? -1), "se guardaron \(m.gastos.book.gastos.count) compras")
        check(m.gastos.book.gastos.allSatisfy { $0.fuente == "Tarjeta" }, "todas dicen que vienen de la tarjeta")
        check(abs(m.dinero.book.ahorrado - 920_770.40) < 0.5, "ahorro total \(m.dinero.book.ahorrado)")
        let perm = { (p: String) in ((try? FileManager.default.attributesOfItem(atPath: p)[.posixPermissions] as? Int) ?? 0) == 0o600 }
        check(perm(g) && perm(d), "los dos archivos son solo tuyos (permiso 600)")

        print("\n== Preguntas ==")
        for q in ["cuánto tengo en general", "cuánto tengo ahorrado", "cuánto debo en la tarjeta", "cuánto tengo en metas", "cuánto tengo en el mes",
                  "cuánto cupo me queda", "cuándo corta la tarjeta", "cuánto tengo en el fondo de emergencia"] {
            let a = DineroAnswers.answer(q, book: m.dinero.book, now: Clock.now)
            print("   «\(q)» → \(a ?? "(sin respuesta)")")
            check(a != nil, "«\(q)» tiene respuesta")
        }

        print("\n== Arrastrar otra vez las MISMAS capturas: no repite nada ==")
        let antes = m.gastos.book.gastos.count
        await m.importCaptures(urls)
        let nuevas = m.chat.compactMap { $0.proposal }.filter { $0.kind == .importExpenses }.count
        check(m.gastos.book.gastos.count == antes, "siguen \(m.gastos.book.gastos.count) compras (antes \(antes))")
        check(nuevas == 1, "no sale una segunda tarjeta de compras (ya estaban todas): \(nuevas)")
        print(SondaTest.bad == 0 ? "\nTODO BIEN" : "\nMAL: \(SondaTest.bad) comprobación(es) fallaron")
    }
}
