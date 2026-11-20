import Foundation
import Testing
@testable import JarvisCore

private var cal: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "America/Bogota")!
    return c
}
private func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12) -> Date {
    cal.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
}
private func g(_ y: Int, _ m: Int, _ d: Int, _ monto: Int, _ cat: ExpenseCategory = .otros, _ nota: String = "") -> Gasto {
    Gasto(fecha: at(y, m, d), monto: monto, categoria: cat.rawValue, nota: nota)
}

@Suite("Gastos: entender la frase")
struct GastosFraseTests {
    @Test("«gasté 38 mil en almuerzo» → 38.000, Comida, almuerzo")
    func basico() throws {
        let d = try #require(ExpenseTalk.parse("gasté 38 mil en almuerzo", now: at(2026, 11, 19), calendar: cal))
        #expect(d.amount == 38_000)
        #expect(d.category == .comida)
        #expect(d.note == "almuerzo")
    }

    @Test("distintas formas de decir el monto")
    func montos() {
        let casos: [(String, Int)] = [
            ("gasté 38k en uber", 38_000), ("pagué 12.000 de bus", 12_000), ("compré café por 5 mil", 5_000),
            ("gasté 1,5 millones en el semestre", 1_500_000), ("gasté 20 lucas en el cine", 20_000),
            ("gasté veinte mil en pizza", 20_000), ("gasté $38.000 en almuerzo", 38_000), ("gasté 15000 en tinto", 15_000),
        ]
        for (frase, esperado) in casos {
            #expect(ExpenseTalk.parse(frase, now: at(2026, 11, 19), calendar: cal)?.amount == esperado, "«\(frase)»")
        }
    }

    @Test("la nota queda limpia aunque el monto vaya en medio")
    func nota() {
        #expect(ExpenseTalk.parse("compré café por 5 mil", calendar: cal)?.note == "café")
        #expect(ExpenseTalk.parse("pagué 12.000 de bus", calendar: cal)?.note == "bus")
        #expect(ExpenseTalk.parse("anota un gasto de 20 mil en uber", calendar: cal)?.note == "uber")
        #expect(ExpenseTalk.parse("gasté 38 mil en almuerzo con Juan", calendar: cal)?.note == "almuerzo con Juan")
    }

    @Test("categorías por palabra")
    func categorias() {
        #expect(ExpenseCategory.guess("uber al centro") == .transporte)
        #expect(ExpenseCategory.guess("matrícula") == .universidad)
        #expect(ExpenseCategory.guess("Netflix") == .suscripciones)
        #expect(ExpenseCategory.guess("cine con amigos") == .ocio)
        #expect(ExpenseCategory.guess("cosas") == .otros)
    }

    @Test("«ayer» y «anteayer» cambian la fecha")
    func fechas() throws {
        let hoy = at(2026, 11, 19)
        let a = try #require(ExpenseTalk.parse("ayer gasté 10 mil en almuerzo", now: hoy, calendar: cal))
        #expect(cal.isDate(a.date, inSameDayAs: at(2026, 11, 18)))
        let b = try #require(ExpenseTalk.parse("gasté 10 mil en almuerzo anteayer", now: hoy, calendar: cal))
        #expect(cal.isDate(b.date, inSameDayAs: at(2026, 11, 17)))
    }

    @Test("lo que NO es un gasto: preguntas, tareas, números sueltos")
    func noEsGasto() {
        for frase in ["¿cuánto he gastado este mes?", "anota comprar café", "gasté mucho hoy", "pagar el internet", "tengo clase a las 14:00",
                      "voy a gastar 20 mil", "mi presupuesto es de 1.800.000", "compré 2 cafés"] {
            #expect(ExpenseTalk.parse(frase, calendar: cal) == nil, "«\(frase)»")
        }
    }

    @Test("presupuesto")
    func presupuesto() {
        #expect(ExpenseTalk.parseBudget("mi presupuesto es 1.800.000") == 1_800_000)
        #expect(ExpenseTalk.parseBudget("ponle presupuesto de 2 millones al mes") == 2_000_000)
        #expect(ExpenseTalk.parseBudget("¿cuál es mi presupuesto?") == nil)
        #expect(ExpenseTalk.parseBudget("gasté 38 mil") == nil)
    }
}

@Suite("Gastos: sumas y análisis")
struct GastosSumasTests {
    private let hoy = at(2026, 11, 19)
    private var libro: [Gasto] {
        [g(2026, 11, 3, 100_000, .comida), g(2026, 11, 3, 50_000, .transporte), g(2026, 11, 19, 62_000, .comida),
         g(2026, 11, 20, 999_000, .ocio),                     // del futuro: no cuenta
         g(2026, 10, 3, 80_000, .comida), g(2026, 10, 25, 500_000, .ocio)]   // octubre
    }

    @Test("totales del mes, de hoy y por categoría")
    func totales() {
        let s = ExpenseStats.month(libro, now: hoy, calendar: cal)
        #expect(s.total == 212_000)
        #expect(s.today == 62_000)
        #expect(s.daily.count == 19)
        #expect(s.daily[2] == 150_000)
        #expect(s.cumulative.last == 212_000)
        #expect(s.categories.first?.name == "Comida")
        #expect(s.categories.first?.total == 162_000)
        #expect(s.peak?.day == 3)
    }

    @Test("proyección, tope diario y comparación con el mes pasado")
    func analisis() throws {
        let s = ExpenseStats.month(libro, now: hoy, calendar: cal)
        #expect(s.average == 11_157)
        #expect(s.projection == 11_157 * 30)
        #expect(s.dailyCap(budget: 1_800_000) == (1_800_000 - 212_000) / 11)
        #expect(s.dailyCap(budget: nil) == nil)
        #expect(s.prevToDate == 80_000)                       // en octubre, hasta el día 19 solo estaba el del día 3
        #expect(abs(try #require(s.changeVsPrev) - (212_000.0 - 80_000.0) / 80_000.0) < 0.0001)
        #expect(s.prevCumulative.count == 31)
    }

    @Test("últimos días cruzan de mes")
    func ultimos() {
        let d = ExpenseStats.lastDays(3, [g(2026, 11, 1, 10_000), g(2026, 10, 31, 5_000)], now: at(2026, 11, 2), calendar: cal)
        #expect(d == [5_000, 10_000, 0])
    }

    @Test("formato de pesos")
    func formato() {
        #expect(Pesos.format(1_284_000) == "$1.284.000")
        #expect(Pesos.format(500) == "$500")
        #expect(Pesos.short(412_000) == "$412k")
        #expect(Pesos.short(1_800_000) == "$1,8 M")
        #expect(Pesos.short(2_000_000) == "$2 M")
    }

    @Test("el archivo se guarda y se lee igual")
    func archivo() throws {
        let book = GastoBook(presupuesto: 1_800_000, gastos: [g(2026, 11, 3, 100_000, .comida, "almuerzo")])
        let data = try #require(book.encoded())
        let back = try #require(GastoBook.decode(data))
        #expect(back == book)
        #expect(GastoBook.decode(Data("no es json".utf8)) == nil)
    }

    @Test("lo que Jarvis nota: presupuesto, ritmo, mes pasado y categoría fuerte")
    func notas() {
        #expect(ExpenseInsights.lines(book: GastoBook(), now: hoy, calendar: cal).first?.contains("primer gasto") == true)
        let sobre = ExpenseInsights.lines(book: GastoBook(presupuesto: 300_000, gastos: libro), now: hoy, calendar: cal)
        #expect(sobre.count == 3)
        #expect(sobre[0].contains("cerraría en $334.710"))          // 11.157 × 30, sobre el presupuesto
        #expect(sobre[1].contains("tope diario"))
        let pasado = ExpenseInsights.lines(book: GastoBook(presupuesto: 100_000, gastos: libro), now: hoy, calendar: cal)
        #expect(pasado[0].contains("Se pasó $112.000"))
        #expect(pasado.contains { $0.contains("165 %") && $0.contains("por encima") })
        #expect(pasado.contains { $0.contains("Comida es lo que más pesa: $162.000 (76 %") })
        let sin = ExpenseInsights.lines(book: GastoBook(gastos: libro), now: hoy, calendar: cal)
        #expect(sin[0].contains("Defina un tope"))
    }

    @Test("preguntas directas con lo anotado")
    func respuestas() throws {
        let book = GastoBook(presupuesto: 300_000, gastos: libro)
        let r = try #require(ExpenseAnswers.answer("¿cuánto he gastado este mes?", book: book, now: hoy, calendar: cal))
        #expect(r.contains("$212.000"))
        #expect(r.contains("Le quedan $88.000"))
        #expect(ExpenseAnswers.answer("¿en qué gasto más?", book: book, now: hoy, calendar: cal)?.contains("Comida") == true)
        #expect(ExpenseAnswers.answer("¿cuánto gasté hoy?", book: book, now: hoy, calendar: cal)?.contains("$62.000") == true)
        #expect(ExpenseAnswers.answer("¿qué hora es?", book: book, now: hoy, calendar: cal) == nil)
        #expect(ExpenseAnswers.answer("¿cuánto he gastado?", book: GastoBook(), now: hoy, calendar: cal)?.contains("ningún gasto") == true)
    }
}
