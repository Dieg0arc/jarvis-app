import Foundation
import JarvisCore

extension AppModel {
    /// Gastos por chat o voz. Devuelve true si la frase era de gastos y ya se atendió.
    ///  · «gasté 38 mil en almuerzo» → tarjeta «Anotar un gasto» (se guarda SOLO con tu clic en Confirmar).
    ///  · «mi presupuesto es 1.800.000» → tarjeta «Definir presupuesto mensual» (igual).
    ///  · «¿cuánto he gastado este mes?» → lo contesta el código con lo anotado, sin modelo.
    /// Una pregunta nunca anota nada.
    func handleExpenses(_ q: String, say: (String) -> Void) -> Bool {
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
        if let answer = DineroAnswers.answer(q, book: dinero.book, now: Clock.now, gastos: gastos.book.gastos) {
            if dinero.book.cobroDia == nil, answer.contains("qué día cobra") { awaitingPayday = true }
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
        if let answer = ExpenseAnswers.answer(q, book: gastos.book, now: Clock.now) {
            say(answer)
            return true
        }
        return false
    }

    /// Lo que puede gastar ahora (la cajita Mes − la tarjeta − lo gastado después, por día hasta el cobro). nil si falta la cajita de Mes.
    var disponible: Disponible? { Presupuesto.calcular(book: dinero.book, gastos: gastos.book.gastos, now: Clock.now) }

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
        case .budget:
            return gastos.setBudget(p.amount)
        case .importExpenses:
            return gastos.addMany(p.imports)              // las compras de la tarjeta: con copia de seguridad y sin repetir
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
