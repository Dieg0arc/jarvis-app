import Foundation

// MARK: - «Ya pagué mi suscripción de iCloud»
//
// No es una pregunta: es un aviso. Jarvis lo anota como gasto (tarjeta + tu clic, con el valor que ya conoce de esa suscripción) y,
// desde ese momento, esa suscripción deja de contarse como «pendiente» en lo que te queda disponible (si no, se restaría dos veces).
// No toca `vida.json`: el «ya pagada» sale de los gastos anotados. Puro: solo Foundation.

public enum PaidSubscription {
    public enum Result: Equatable {
        /// La tarjeta para anotar el pago.
        case draft(ExpenseDraft)
        /// La suscripción es en dólares: sin los pesos reales no se anota nada (se inventaría una tasa).
        case needsPesos(String)
    }

    private static func words(_ s: String) -> [String] { ProjectBook.words(s) }

    /// ¿Estas palabras hablan de esta suscripción? («icloud», «crunchy» por Crunchyroll, «prime» por Amazon Prime.)
    public static func matches(_ s: LifeBook.Subscription, words w: [String]) -> Bool {
        let tokens = words(s.name).filter { $0.count >= 4 }
        return w.contains { word in word.count >= 4 && tokens.contains { $0.hasPrefix(word) || word.hasPrefix($0) } }
    }

    private static let paidVerbs: Set<String> = ["pague", "pagado", "pagamos", "pagaron", "cobraron", "debitaron", "descontaron"]
    private static let questionWords: Set<String> = ["cuando", "cuanto", "cuanta", "cual", "cuales", "que", "como", "donde", "quien", "debo"]
    private static let amountWords: Set<String> = ["mil", "millon", "millones", "lucas", "luca", "pesos"]

    /// «ya pagué mi suscripción de iCloud», «ya me cobraron Spotify», «ayer pagué Crunchyroll».
    /// nil si no es eso: una pregunta («¿cuándo pago iCloud?»), una frase con monto («pagué 12.900 de iCloud», esa va por gastos) o sin suscripción conocida.
    public static func match(_ text: String, life: LifeBook, now: Date, calendar cal: Calendar = .current) -> Result? {
        if text.rangeOfCharacter(from: .decimalDigits) != nil { return nil }
        let w = words(text)
        guard w.contains(where: { paidVerbs.contains($0) }),
              !w.contains(where: { questionWords.contains($0) || amountWords.contains($0) }),
              let s = life.subscriptions.first(where: { matches($0, words: w) }) else { return nil }
        if !(s.currency.uppercased() == "COP" || s.currency.isEmpty) {
            return .needsPesos("\(s.name) se cobra en dólares (\(LifeBook.money(s.amount, s.currency))), señor, y no sé cuántos pesos le salió. Dígame, por ejemplo: «pagué 85 mil de \(s.name)», y lo anoto.")
        }
        let ago = (w.contains("anteayer") || w.contains("antier")) ? 2 : (w.contains("ayer") ? 1 : 0)
        let day = cal.date(byAdding: .day, value: -ago, to: now) ?? now
        return .draft(ExpenseDraft(amount: Int(s.amount.rounded()), category: .suscripciones, note: s.name, date: day))
    }

    /// ¿Esta suscripción ya está pagada para su próximo cobro (`due`)? Sí si hay un gasto de «Suscripciones» con su nombre desde 10 días antes
    /// (pagar un poco antes cuenta; el pago de hace un mes no).
    public static func isPaid(_ s: LifeBook.Subscription, gastos: [Gasto], dueOn due: Date, calendar cal: Calendar = .current) -> Bool {
        guard let since = cal.date(byAdding: .day, value: -10, to: cal.startOfDay(for: due)) else { return false }
        return gastos.contains { g in
            g.categoria == ExpenseCategory.suscripciones.rawValue && g.diaReal >= since && matches(s, words: words(g.nota))
        }
    }
}
