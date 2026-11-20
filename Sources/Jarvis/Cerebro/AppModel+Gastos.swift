import Foundation
import JarvisCore

extension AppModel {
    /// Gastos por chat o voz. Devuelve true si la frase era de gastos y ya se atendió.
    ///  · «gasté 38 mil en almuerzo» → tarjeta «Anotar un gasto» (se guarda SOLO con tu clic en Confirmar).
    ///  · «mi presupuesto es 1.800.000» → tarjeta «Definir presupuesto mensual» (igual).
    ///  · «¿cuánto he gastado este mes?» → lo contesta el código con lo anotado, sin modelo.
    /// Una pregunta nunca anota nada.
    func handleExpenses(_ q: String, say: (String) -> Void) -> Bool {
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

    /// Al pulsar Confirmar en una tarjeta de gasto o de presupuesto.
    func confirmExpense(_ p: Proposal) -> (ok: Bool, text: String) {
        switch p.kind {
        case .expense:
            let cat = ExpenseCategory(rawValue: p.category) ?? .otros
            return gastos.add(ExpenseDraft(amount: p.amount, category: cat, note: p.note, date: p.expenseDate ?? Clock.now))
        case .budget:
            return gastos.setBudget(p.amount)
        default:
            return (false, "Eso no es un gasto.")
        }
    }
}
