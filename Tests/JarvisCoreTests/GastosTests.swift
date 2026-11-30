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

    @Test("compras con el día equivocado: se listan numeradas y «la 1, 2 y 3 son del 19» las pasa de día (solo el día)")
    func cambiarDia() throws {
        // Hoy 20 de noviembre: tres compras anotadas de madrugada el 20 que eran del 19, y dos que sí son del 20.
        let ahora = at(2026, 11, 20, 14)
        func a(_ h: Int, _ m: Int, _ nota: String) -> Gasto {
            Gasto(fecha: cal.date(from: DateComponents(year: 2026, month: 11, day: 20, hour: h, minute: m))!, monto: 10_000, categoria: "Comida", nota: nota)
        }
        let book = GastoBook(gastos: [a(1, 5, "uno"), a(1, 10, "dos"), a(1, 20, "tres"), a(11, 0, "cuatro"), a(12, 30, "cinco")])
        // 1) preguntar por el 20 (ayer lo era de ayer; hoy es hoy: se dice «del 20»).
        let day = try #require(ExpenseDateFix.askedDay("¿qué compras tengo del 20?", now: ahora, calendar: cal))
        let lista = ExpenseDateFix.listing(book: book, day: day, now: ahora, calendar: cal)
        #expect(lista.ids.count == 5 && lista.text.contains("1) uno") && lista.text.contains("5) cinco") && !lista.text.contains("son del 19"))   // sin frase de ayuda: Diego no la quiere
        // 2) «la 1, 2 y 3 son del 19»
        let m = try #require(ExpenseDateFix.parseMove("la 1, 2 y 3 son del 19", now: ahora, calendar: cal))
        #expect(m.numbers == [1, 2, 3] && !m.all && cal.component(.day, from: m.target) == 19)   // el 19 NO se confunde con un número de la lista
        #expect(ExpenseDateFix.parseMove("la primera y la segunda son de ayer", now: ahora, calendar: cal)?.numbers == [1, 2])
        #expect(ExpenseDateFix.parseMove("todas son del 19", now: ahora, calendar: cal)?.all == true)
        #expect(ExpenseDateFix.parseMove("qué compras tengo del 20", now: ahora, calendar: cal) == nil)   // sin «son/pasa…» no es una orden
        // 3) aplicar: solo cambia `dia`; `fecha` (cuándo se anotó) queda igual y los totales por día se mueven.
        var movido = book
        for i in 0..<3 { movido.gastos[i].dia = m.target }
        #expect(movido.gastos[0].fecha == book.gastos[0].fecha && cal.component(.day, from: movido.gastos[0].diaReal) == 19)
        #expect(ExpenseStats.month(movido.gastos, now: ahora, calendar: cal).today == 20_000)       // hoy quedan solo cuatro y cinco
        #expect(ExpenseStats.month(book.gastos, now: ahora, calendar: cal).today == 50_000)
        let del19 = ExpenseDateFix.listing(book: movido, day: m.target, now: ahora, calendar: cal)
        #expect(del19.ids.count == 3 && del19.text.contains("tres compras") == false && del19.text.contains("3 compras"))
    }

    @Test("«la uno es del 19» con palabras; «estas dos son del 19» NO se toma como la 2; sin números se pregunta")
    func conPalabras() {
        let ahora = at(2026, 11, 21, 14)
        #expect(ExpenseDateFix.parseMove("la uno es del 19", now: ahora, calendar: cal)?.numbers == [1])
        #expect(ExpenseDateFix.parseMove("la dos y la tres son del 19", now: ahora, calendar: cal)?.numbers == [2, 3])
        #expect(ExpenseDateFix.parseMove("estas dos son del 19", now: ahora, calendar: cal) == nil)
        #expect(ExpenseDateFix.looksLikeMove("estas dos son del 19", now: ahora, calendar: cal))     // → «¿cuáles, señor?»
        #expect(!ExpenseDateFix.looksLikeMove("qué compras tengo del 20", now: ahora, calendar: cal))
    }

    @Test("la nota no arrastra «necesito que registres»")
    func notaLimpia() throws {
        let d = try #require(ExpenseTalk.parse("necesito que registres que gasté 72 mil en comida", now: at(2026, 11, 20), calendar: cal))
        #expect(d.amount == 72_000 && d.note == "comida", "nota: «\(d.note)»")
        // «jarvis» es a quién le hablas, no parte de la compra (el error real: «jarvis en gasolineria»).
        let g = try #require(ExpenseTalk.parse("jarvis gasté 157.220 en gasolineria ayer", now: at(2026, 11, 21), calendar: cal))
        #expect(g.amount == 157_220 && g.note == "gasolineria", "nota: «\(g.note)»")
    }

    @Test("las notas viejas se muestran limpias (solo en pantalla)")
    func notaParaMostrar() {
        #expect(ExpenseNote.display("Jarvis en comida", category: "Comida") == "Comida")
        #expect(ExpenseNote.display("Necesito que registres de de en comida", category: "Comida") == "Comida")
        #expect(ExpenseNote.display("Jarvis en gasolineria", category: "Otros") == "Gasolineria")
        #expect(ExpenseNote.display("Bebida comida", category: "Comida") == "Bebida comida")
        #expect(ExpenseNote.display("Ensalada de frutas", category: "Otros") == "Ensalada de frutas")
        #expect(ExpenseNote.display("", category: "Salud") == "Salud")
    }

    @Test("un gastos.json viejo (sin «dia») se sigue leyendo, y el campo nuevo se guarda y vuelve")
    func compatible() throws {
        let viejo = #"{"gastos":[{"id":"6E8F6B2A-1111-4222-8333-444455556666","fecha":"2026-11-20T06:05:00Z","monto":1000,"categoria":"Comida","nota":"x"}]}"#
        let b = try #require(GastoBook.decode(Data(viejo.utf8)))
        #expect(b.gastos.count == 1 && b.gastos[0].dia == nil && b.gastos[0].diaReal == b.gastos[0].fecha)
        var n = b
        let otroDia = ISO8601DateFormatter().date(from: "2026-11-19T17:00:00Z")!
        n.gastos[0].dia = otroDia
        let ida = try #require(n.encoded())
        #expect(GastoBook.decode(ida)?.gastos[0].dia == otroDia)
    }

    @Test("«¿qué gasté ayer?» contesta lo de AYER (no el total del mes), y si no hay nada lo dice sin inventar")
    func ayer() throws {
        let book = GastoBook(gastos: libro + [g(2026, 11, 18, 38_000, .comida, "almuerzo"), g(2026, 11, 18, 12_000, .transporte, "taxi")])
        for q in ["¿qué gasté ayer?", "cuánto gasté ayer", "¿ya anotaste los gastos de ayer?", "mis gastos de ayer"] {
            let r = try #require(ExpenseAnswers.answer(q, book: book, now: hoy, calendar: cal), "«\(q)»")
            #expect(r.contains("$50.000") && r.contains("almuerzo $38.000") && r.contains("taxi $12.000") && !r.contains("Este mes"), "«\(q)» → \(r)")
        }
        // Anteayer no tiene nada anotado: no inventa, y dice cómo anotarlo.
        let vacio = try #require(ExpenseAnswers.answer("¿qué gasté anteayer?", book: book, now: hoy, calendar: cal))
        #expect(vacio.contains("ningún gasto anotado") && vacio.contains("anteayer"))
        // «hoy» sigue igual.
        #expect(ExpenseAnswers.answer("¿cuánto gasté hoy?", book: book, now: hoy, calendar: cal)?.contains("$62.000") == true)
    }
}
