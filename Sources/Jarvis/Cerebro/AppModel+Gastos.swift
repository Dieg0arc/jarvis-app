import Foundation
import JarvisCore

extension AppModel {
    /// Gastos por chat o voz. Devuelve true si la frase era de gastos y ya se atendió.
    ///  · «gasté 38 mil en almuerzo» → tarjeta «Anotar un gasto» (se guarda SOLO con tu clic en Confirmar).
    ///  · «mi presupuesto es 1.800.000» → tarjeta «Definir presupuesto mensual» (igual).
    ///  · «¿cuánto he gastado este mes?» → lo contesta el código con lo anotado, sin modelo.
    /// Una pregunta nunca anota nada.
    /// `plainChat`: el router lo dejó como charla normal (ni tarea, ni app, ni evento…). Solo entonces se aplica la red de seguridad de la plata.
    func handleExpenses(_ q: String, say: (String) -> Void, plainChat: Bool = false) -> Bool {
        // «sé puntual» justo después de una respuesta de plata: la cifra sola, calculada por el código (antes se iba al modelo, que inventaba «720 dólares»).
        let afterMoney = moneyFollowUp
        moneyFollowUp = false
        if afterMoney, DineroAnswers.asksShort(q) {
            moneyFollowUp = true
            if let d = disponible { say(Presupuesto.onlyValue(d)) } else { say("Todavía no sé cuánto tiene en su cajita de Mes, señor.") }
            return true
        }
        // «Mi tarjeta corta el 28, avísame dos días antes» / «hazme un recordatorio de la tarjeta como el de iCloud»: lo guarda Jarvis
        // al decirlo (es una orden tuya) y se repite todos los meses. Va ANTES de las respuestas: «mi fecha de corte es el 28» no es una pregunta.
        if awaitingCutDay {
            awaitingCutDay = false
            if let day = CardTalk.plainDay(q) { say(applyCut(day: day, daysBefore: nil)); return true }
        }
        // «Dígame qué día cobra» → «el 28»: es la respuesta (antes se iba al modelo, que se inventaba una cifra).
        if awaitingPayday {
            awaitingPayday = false
            if let day = CardTalk.plainDay(q) { say(applyMoney(.setPayday(day))); return true }
        }
        // «La 1, 2 y 3 son del 19»: sobre la lista numerada que Jarvis acaba de mostrar. No cambia nada solo: sale una tarjeta (antes → después).
        if !dateFixIds.isEmpty, let move = ExpenseDateFix.parseMove(q, now: Clock.now) {
            if let msg = proposeDateMove(move) { say(msg) }
            return true
        }
        // «Esas son del 19» sin decir cuáles: se pregunta (antes se iba al modelo, que decía «no puedo cambiar fechas»).
        if !dateFixIds.isEmpty, ExpenseDateFix.looksLikeMove(q, now: Clock.now) {
            say("¿Cuáles, señor? Dígame los números de la lista, por ejemplo: «la 1 y la 2 son del 19», o «todas son del 19».")
            return true
        }
        // «Ya pagué mi suscripción de iCloud»: es un aviso, no una pregunta. Sale la tarjeta para anotarlo (con tu clic) y desde ahí ya no cuenta como pendiente.
        if let life = liveLife, let paid = PaidSubscription.match(q, life: life, now: Clock.now) {
            switch paid {
            case .draft(let draft):
                say("Claro, señor, anoto el pago de \(draft.note):")
                chat.append(ChatMessage(role: .assistant, text: "", proposal: .expense(draft)))
            case .needsPesos(let msg):
                say(msg)
            }
            return true
        }
        // «Me pagan el 28» / «en la cajita de mes tengo 720 mil»: lo guarda Jarvis al decirlo y te cuenta cuánto puedes gastar.
        if let money = MoneyTalk.parse(q) {
            say(applyMoney(money))
            return true
        }
        if let order = CardTalk.parse(q) {
            switch order {
            case .setCut(let day, let before):
                say(applyCut(day: day, daysBefore: before))
            case .enableReminder(let before):
                if let day = dinero.book.corteDia {
                    say(applyCut(day: day, daysBefore: before))
                } else {
                    awaitingCutDay = true
                    say("Con gusto, señor. ¿Qué día del mes corta su tarjeta de crédito?")
                }
            }
            return true
        }
        // «¿Cuánto tengo en general?», «¿cuánto debo?», «¿cuánto tengo en metas?»: lo contesta el código con lo que anotaste.
        if let answer = DineroAnswers.answer(q, book: dinero.book, now: Clock.now, gastos: gastos.book.gastos, ingresos: gastos.book.ingresos, life: liveLife) {
            if dinero.book.cobroDia == nil, answer.contains("qué día cobra") { awaitingPayday = true }
            moneyFollowUp = true
            say(answer)
            return true
        }
        if let amount = ExpenseTalk.parseBudget(q) {
            chat.append(ChatMessage(role: .assistant, text: "", proposal: .budget(amount)))
            return true
        }
        if let draft = ExpenseTalk.parse(q, now: Clock.now) {
            chat.append(ChatMessage(role: .assistant, text: "", proposal: .expense(draft)))
            return true
        }
        // «Me dieron 36.000 pesos», «agrega un ingreso de 36.000»: tarjeta «Anotar un ingreso» (suma a la cajita Mes con tu clic).
        if let income = ExpenseTalk.parseIncome(q, now: Clock.now) {
            chat.append(ChatMessage(role: .assistant, text: "", proposal: .income(income)))
            return true
        }
        if let answer = ExpenseAnswers.answer(q, book: gastos.book, now: Clock.now) {
            // Si pidió las compras de un día, quedan numeradas: tu próxima frase puede decir cuáles son de otro día.
            if let day = ExpenseDateFix.askedDay(q, now: Clock.now) {
                dateFixIds = ExpenseDateFix.listing(book: gastos.book, day: day, now: Clock.now).ids
            }
            say(answer)
            return true
        }
        // Habla de SU plata y ninguna regla la entendió: no se la dejo al modelo (inventa cifras y hasta dólares).
        if plainChat, DineroAnswers.isAboutMyMoney(q) {
            say("No estoy seguro de qué quiere saber de su plata, señor, y prefiero no inventar. Pruebe: «cuánta plata tengo disponible», «cuánto debo en la tarjeta», «cuánto tengo ahorrado» o «cuánto gasté este mes».")
            return true
        }
        return false
    }

    /// «La 1, 2 y 3 son del 19»: arma la tarjeta con antes → después. Devuelve un texto solo si no hay tarjeta que mostrar.
    private func proposeDateMove(_ m: ExpenseDateFix.Move) -> String? {
        let ids = dateFixIds
        let picked = m.all ? Array(1...max(ids.count, 1)) : m.numbers
        if picked.contains(where: { $0 < 1 || $0 > ids.count }) {
            return "Solo tengo \(ids.count) \(ids.count == 1 ? "compra" : "compras") en esa lista, señor. Dígame los números del 1 al \(ids.count)."
        }
        let cal = Calendar.current
        var moves: [ExpenseMove] = []
        for n in picked {
            guard let g = gastos.book.gastos.first(where: { $0.id == ids[n - 1] }), !cal.isDate(g.diaReal, inSameDayAs: m.target) else { continue }
            moves.append(ExpenseMove(id: g.id, label: g.nota.isEmpty ? g.categoria.lowercased() : g.nota, amount: g.monto, from: g.diaReal, to: m.target))
        }
        guard !moves.isEmpty else { return "Esas ya están en ese día, señor." }
        dateFixIds = []
        chat.append(ChatMessage(role: .assistant, text: "", proposal: .moveExpenses(moves)))
        return nil
    }

    /// Lo que puede gastar ahora (la cajita Mes − la tarjeta − lo gastado después, por día hasta el cobro). nil si falta la cajita de Mes.
    var disponible: Disponible? { Presupuesto.calcular(book: dinero.book, gastos: gastos.book.gastos, ingresos: gastos.book.ingresos, now: Clock.now, life: liveLife) }

    /// «Me pagan el 28» / «en la cajita de mes tengo 720 mil»: se guarda al decirlo y se cuenta cuánto queda para gastar.
    func applyMoney(_ order: MoneyOrder) -> String {
        let text = applyMoneyText(order)
        if dinero.book.cobroDia == nil, text.contains("qué día cobra") { awaitingPayday = true }
        return text
    }

    private func applyMoneyText(_ order: MoneyOrder) -> String {
        switch order {
        case .setPayday(let day):
            let r = dinero.setCobro(dia: day)
            guard r.ok else { return r.text }
            return "Listo, señor. Su fecha de cobro es el \(day) de cada mes." + (disponible.map { " " + Presupuesto.text($0) } ?? "")
        case .setCajita(let role, let saldo):
            let r = dinero.setCajita(role: role, saldo: saldo)
            guard r.ok else { return r.text }
            let name = dinero.book.cajitas.first { Presupuesto.role(of: $0) == role }?.name ?? "la cajita"
            let base = "Listo, señor. En «\(name)» tiene \(Pesos.format(Int(saldo.rounded())))."
            return role == .mes ? base + (disponible.map { " " + Presupuesto.text($0) } ?? "") : base
        }
    }

    /// Guarda el día de corte (cada mes) y cuántos días antes avisar, y lo cuenta: cuándo es el próximo corte y cuándo te va a avisar.
    func applyCut(day: Int, daysBefore: Int?) -> String {
        let before = min(max(daysBefore ?? dinero.book.corte?.avisoDias ?? 2, 0), 15)
        let r = dinero.setCorte(dia: day, avisoDias: before)
        guard r.ok else { return r.text }
        let cal = Calendar.current
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "d 'de' MMMM"
        guard let next = dinero.book.nextCut(from: Clock.now) else { return "Listo, señor. Su tarjeta corta el \(day) de cada mes." }
        let warn = cal.date(byAdding: .day, value: -before, to: next) ?? next
        let when = before == 0 ? "ese mismo día" : before == 1 ? "un día antes" : "\(before) días antes"
        Task { @MainActor in postCardCutNotice() }      // si ya estamos dentro de la ventana, el aviso sale justo después del «Listo»
        return "Listo, señor. Su tarjeta corta el \(day) de cada mes y le aviso \(when) para que pague. El próximo corte es el \(f.string(from: next)); le aviso el \(f.string(from: warn)). Se repite todos los meses."
    }

    /// Al pulsar Confirmar en una tarjeta de gasto o de presupuesto.
    func confirmExpense(_ p: Proposal) -> (ok: Bool, text: String) {
        switch p.kind {
        case .expense:
            let cat = ExpenseCategory(rawValue: p.category) ?? .otros
            let r = gastos.add(ExpenseDraft(amount: p.amount, category: cat, note: p.note, date: p.expenseDate ?? Clock.now))
            // Después de anotar un gasto, cuánto le queda para gastar hasta el cobro.
            if r.ok, let d = disponible { return (true, r.text + " · " + Presupuesto.short(d)) }
            return r
        case .income:
            let r = gastos.addIncome(IncomeDraft(amount: p.amount, note: p.note, date: p.expenseDate ?? Clock.now))
            // Después de anotar plata que entró, cuánto puede gastar ahora.
            if r.ok, let d = disponible { return (true, r.text + " · " + Presupuesto.short(d)) }
            return r
        case .budget:
            return gastos.setBudget(p.amount)
        case .importExpenses:
            return gastos.addMany(p.imports)              // las compras de la tarjeta: con copia de seguridad y sin repetir
        case .moveExpenses:
            return gastos.moveDays(p.moves)               // cambia solo el DÍA de esas compras, con copia de seguridad, y solo con tu clic
        case .savings:
            return dinero.setCajitas(p.cajitas)
        case .card:
            guard let c = p.cardSummary else { return (false, "Falta la tarjeta.") }
            return dinero.setTarjeta(c)
        default:
            return (false, "Eso no es un gasto.")
        }
    }

    /// Arrastraste capturas de la app del banco al chat: se leen AQUÍ, en tu Mac (sin internet), y Jarvis arma una tarjeta con las
    /// compras de la tarjeta, otra con tus cajitas y otra con la deuda. Nada se guarda hasta que confirmes cada una.
    func importCaptures(_ urls: [URL]) async {
        let images = urls.filter { ["png", "jpg", "jpeg", "heic", "tiff", "gif", "bmp"].contains($0.pathExtension.lowercased()) }
        guard !images.isEmpty else {
            chat.append(ChatMessage(role: .assistant, text: "Solo sé leer capturas (imágenes), señor. Arrástreme las capturas de su tarjeta y de sus cajitas."))
            return
        }
        chat.append(ChatMessage(role: .user, text: images.count == 1 ? "(Arrastró 1 captura)" : "(Arrastró \(images.count) capturas)"))
        let now = Clock.now
        let read: [(day: Date, lines: [OCRLine])] = await Task.detached {
            images.map { (CaptureOCR.captureDay(of: $0, now: now), CaptureOCR.lines(in: $0)) }
        }.value
        var purchases: [[CardPurchase]] = []
        var cajitas: ([Cajita], Double?)?
        var card: CardSummary?
        var unknown = 0
        for r in read {
            switch CaptureReader.read(r.lines, today: r.day) {
            case .purchases(let p): purchases.append(p)
            case .cajitas(let c, let total): cajitas = (c, total)
            case .card(let c): card = c
            case .unknown: unknown += 1
            }
        }
        presentImport(purchases: purchases, cajitas: cajitas, card: card, unknown: unknown)
    }

    /// «compras de la tarjeta: …; mis cajitas: …; mi tarjeta: deuda …»: lo mismo que las capturas, pero ESCRITO. Devuelve true si la
    /// frase era una lista de esas (si no, sigue su camino normal). Se separa con «;» o con renglones.
    func handleTextImport(_ q: String) -> Bool {
        guard let r = TextImport.parse(q, today: Clock.now) else { return false }
        presentImport(purchases: r.purchases.isEmpty ? [] : [r.purchases], cajitas: r.cajitas.isEmpty ? nil : (r.cajitas, nil), card: r.card, unknown: 0)
        return true
    }

    /// Arma las tarjetas de confirmación con lo leído (de capturas o de texto). Nada se guarda hasta que confirmes cada una.
    func presentImport(purchases: [[CardPurchase]], cajitas: ([Cajita], Double?)?, card: CardSummary?, unknown: Int) {
        var said: [String] = []
        if !purchases.isEmpty {
            let merged = CardImport.merge(purchases, source: "Tarjeta")
            let fresh = merged.expenses.filter { !gastos.isDuplicate($0) }
            let already = merged.expenses.count - fresh.count
            var notes: [String] = []
            if merged.pending > 0 { notes.append("No cuento \(merged.pending) en proceso (todavía no son compras).") }
            if merged.undated > 0 { notes.append("No pude saber la fecha de \(merged.undated) (empezaban antes de la primera fecha visible): arrástreme también la captura anterior.") }
            if already > 0 { notes.append("\(already) ya estaban anotadas: no las repito.") }
            if fresh.isEmpty {
                said.append(already > 0 ? "Esas compras ya estaban todas anotadas, señor." : "No encontré compras que pueda anotar en esas capturas, señor.")
            } else {
                chat.append(ChatMessage(role: .assistant, text: "", proposal: .importExpenses(fresh, notes: notes.isEmpty ? nil : notes.joined(separator: " "))))
            }
        }
        if let (list, total) = cajitas {
            let sum = list.reduce(0) { $0 + $1.saldo }
            let off = total.flatMap { abs($0 - sum) > 1 ? "Ojo: la suma de las cajitas (\(Pesos.format(Int(sum.rounded())))) no cuadra con el total de la pantalla (\(Pesos.format(Int($0.rounded())))). Revíselo antes de confirmar." : nil }
            chat.append(ChatMessage(role: .assistant, text: "", proposal: .savings(list, notes: off)))
        }
        if let c = card { chat.append(ChatMessage(role: .assistant, text: "", proposal: .card(c))) }
        if unknown > 0 { said.append(unknown == 1 ? "Una captura no la pude entender, señor: ¿es de la app del banco?" : "\(unknown) capturas no las pude entender, señor: ¿son de la app del banco?") }
        if !said.isEmpty { chat.append(ChatMessage(role: .assistant, text: said.joined(separator: " "))) }
    }
}
