import Foundation
import Testing
@testable import JarvisCore

/// Viernes 20 de noviembre de 2026, 12:17.
private let hoy: Date = {
    var c = DateComponents(); c.year = 2026; c.month = 11; c.day = 20; c.hour = 12; c.minute = 17
    return Calendar.current.date(from: c)!
}()

private func dia(_ d: Int, _ m: Int = 11, _ y: Int = 2026) -> Date { Calendar.current.date(from: DateComponents(year: y, month: m, day: d))! }
private func L(_ t: String, _ x: Double, _ y: Double) -> OCRLine { OCRLine(t, x: x, y: y) }

/// Una fila de la pantalla de compras: comercio y hora a la izquierda, monto a la derecha (comercios inventados).
private func fila(_ comercio: String, _ hora: String, _ monto: String, y: Double) -> [OCRLine] {
    [L(comercio, 0.2, y), L(hora, 0.2, y + 0.026), L(monto, 0.735, y + 0.002), L("a 1 meses", 0.786, y + 0.026)]
}

@Suite("Capturas del banco: se entienden por su posición")
struct CapturasTests {
    @Test("montos con puntos de miles y coma decimal")
    func pesos() {
        #expect(CaptureReader.pesos("$15.800,00") == 15_800)
        #expect(CaptureReader.pesos("$ 920.770,40") == 920_770.4)
        #expect(CaptureReader.pesos("T$ 103.712,32") == 103_712.32)
        #expect(CaptureReader.pesos("$3.200,00") == 3_200)
        #expect(CaptureReader.pesos("$1.454.330,00") == 1_454_330)
        #expect(CaptureReader.pesos("sin monto") == nil)
    }

    @Test("«Ayer», «Martes», «Sábado» y un «Jueves» más viejo que el sábado de arriba")
    func encabezados() {
        #expect(CaptureReader.header("Ayer", today: hoy) == dia(19))
        #expect(CaptureReader.header("Hoy", today: hoy) == dia(20))
        #expect(CaptureReader.header("Martes", today: hoy) == dia(17))
        #expect(CaptureReader.header("Sábado", today: hoy) == dia(14))
        #expect(CaptureReader.header("Jueves", today: hoy, before: dia(14)) == dia(12))       // el error real: no es el jueves 19
        #expect(CaptureReader.header("Jueves", today: hoy) == dia(12))                        // aunque se haya cortado el «Sábado» de arriba
        #expect(CaptureReader.header("Jueves", today: dia(19)) == dia(12))                    // hecha un jueves: hoy se diría «Hoy»
        #expect(CaptureReader.header("06 nov", today: hoy) == dia(6))
        #expect(CaptureReader.header("30 dic", today: dia(5, 1, 2027)) == dia(30, 12, 2026))   // de enero, «30 dic» es del año pasado
        #expect(CaptureReader.header("Armenia", today: hoy) == nil)
        #expect(CaptureReader.header("12:30", today: hoy) == nil)
    }

    @Test("pantalla de compras: cada monto con su comercio, hora y día; «En proceso» marcada")
    func compras() {
        var lines: [OCRLine] = [L("12:17", 0.1, 0.03), L("Ayer", 0.05, 0.12), L("Martes", 0.05, 0.27), L("Sábado", 0.05, 0.45), L("Jueves", 0.05, 0.63)]
        lines += fila("Comercio Uno", "13:38 - En proceso", "$72.000,00", y: 0.17)
        lines += fila("Tienda Dos", "12:30", "$9.900,00", y: 0.32)
        lines += fila("Farmacia Tres", "21:47", "$83.650,00", y: 0.50)
        lines += fila("Cafe Cuatro", "20:02", "$15.500,00", y: 0.68)
        guard case .purchases(let p) = CaptureReader.read(lines, today: hoy) else { Issue.record("debía ser una pantalla de compras"); return }
        #expect(p.map(\.merchant) == ["Comercio Uno", "Tienda Dos", "Farmacia Tres", "Cafe Cuatro"])
        #expect(p.map(\.amount) == [72_000, 9_900, 83_650, 15_500])
        #expect(p.map(\.day) == [dia(19), dia(17), dia(14), dia(12)])
        #expect(p.map(\.minutes) == [13 * 60 + 38, 12 * 60 + 30, 21 * 60 + 47, 20 * 60 + 2])
        #expect(p.map(\.pending) == [true, false, false, false])
    }

    @Test("pantalla de cajitas: nombre en dos líneas, saldo, y NO confunde «lo que ha crecido»")
    func cajitas() {
        let lines = [L("Cajitas", 0.43, 0.094), L("Total agregado", 0.053, 0.14), L("$ 920.770,40", 0.053, 0.18), L("Así ha crecido tu dinero", 0.057, 0.226),
                     L("↑ $ 184.393,76", 0.062, 0.264), L("Tu ahorro puede crecer con las tasas", 0.044, 0.388),
                     L("9,35%", 0.176, 0.584), L("Fondo de emergencia - NO", 0.314, 0.507), L("TOCAR", 0.314, 0.531), L("$ 100.122,52", 0.314, 0.563), L("T$ 103.712,32", 0.32, 0.592),
                     L("Ahorro metas", 0.314, 0.661), L("$ 100.122,52", 0.311, 0.693), L("$ 66.706,96", 0.323, 0.723),       // sin la flecha: no lleva nombre antes
                     L("Mes", 0.318, 0.799), L("$ 720.525,36", 0.311, 0.832), L("T$ 13.974,48", 0.323, 0.862)]
        guard case .cajitas(let c, let total) = CaptureReader.read(lines, today: hoy) else { Issue.record("debía ser la pantalla de cajitas"); return }
        #expect(c.map(\.name) == ["Fondo de emergencia - NO TOCAR", "Ahorro metas", "Mes"])
        #expect(c.map(\.saldo) == [100_122.52, 100_122.52, 720_525.36])
        #expect(total == 920_770.4)
        #expect(abs(c.reduce(0) { $0 + $1.saldo } - 920_770.4) < 0.01)       // la suma cuadra con el total de la pantalla
    }

    @Test("pantalla de la tarjeta: deuda, cupo y corte")
    func tarjeta() {
        let lines = [L("Deuda total", 0.05, 0.22), L("$473.670,00", 0.05, 0.25), L("Fecha de corte 28 NOV", 0.05, 0.32), L("Cupo disponible $1.454.330,00", 0.05, 0.35),
                     L("Abonar", 0.2, 0.41), L("Gestionar", 0.4, 0.41)]
        guard case .card(let c) = CaptureReader.read(lines, today: hoy) else { Issue.record("debía ser la pantalla de la tarjeta"); return }
        #expect(c.deuda == 473_670 && c.cupo == 1_454_330 && c.corteDia == 28 && c.corteMes == 11)
    }

    @Test("lo que no es una pantalla del banco no se inventa")
    func nada() {
        #expect(CaptureReader.read([L("Hola", 0.4, 0.5), L("Mi foto", 0.3, 0.6)], today: hoy) == .unknown)
        #expect(CaptureReader.read([], today: hoy) == .unknown)
    }
}

@Suite("Lo mismo, pero escrito (sin imágenes)")
struct TextoEscritoTests {
    @Test("compras en una sola línea separadas por «;» y también por renglones")
    func compras() {
        let uno = TextImport.parse("compras de la tarjeta: 1 nov 02:52 Tienda Uno $3.200; 5 nov 20:08 Cafe Dos Norte $75.540; 7 nov 17:42 Cine Tres $46.000", today: hoy)
        #expect(uno?.purchases.map(\.merchant) == ["Tienda Uno", "Cafe Dos Norte", "Cine Tres"])
        #expect(uno?.purchases.map(\.amount) == [3_200, 75_540, 46_000])
        #expect(uno?.purchases.map(\.day) == [dia(1), dia(5), dia(7)])
        #expect(uno?.purchases.first?.minutes == 2 * 60 + 52)
        let dos = TextImport.parse("compras de la tarjeta:\n1 nov 02:52 Tienda Uno $3.200\n5 nov 20:08 Cafe Dos $75.540", today: hoy)
        #expect(dos?.purchases.count == 2)
    }

    @Test("«ayer», un día de la semana, sin hora y con comercios con números o asteriscos")
    func formas() {
        let r = TextImport.parse("compras de la tarjeta: ayer 20:02 Bold Sa*Exotica $15.500; martes Tienda D1 Armenia Alam $17.480; 17 nov 12:30 Armenia 9900", today: hoy)
        #expect(r?.purchases.map(\.merchant) == ["Bold Sa*Exotica", "Tienda D1 Armenia Alam", "Armenia"])
        #expect(r?.purchases.map(\.amount) == [15_500, 17_480, 9_900])
        #expect(r?.purchases.map(\.day) == [dia(19), dia(17), dia(17)])
        #expect(r?.purchases[1].minutes == nil)
    }

    @Test("cajitas y tarjeta, las tres secciones en un mismo mensaje")
    func tresSecciones() {
        let t = "mis cajitas: Fondo de emergencia - NO TOCAR $100.122,52; Ahorro metas $100.122,52; Mes $720.525,36 mi tarjeta: deuda $473.670; cupo $1.454.330; corte 28 nov compras de la tarjeta: 1 nov 02:52 Tienda Uno $3.200"
        let r = TextImport.parse(t, today: hoy)
        #expect(r?.cajitas.map(\.name) == ["Fondo de emergencia - NO TOCAR", "Ahorro metas", "Mes"])
        #expect(r?.cajitas.map(\.saldo) == [100_122.52, 100_122.52, 720_525.36])
        #expect(r?.card == CardSummary(deuda: 473_670, cupo: 1_454_330, corteDia: 28, corteMes: 11))
        #expect(r?.purchases.count == 1)
    }

    @Test("lo que no es una lista no se toca: un gasto suelto, una charla, una tarjeta sin dos puntos")
    func noEsLista() {
        for q in ["gasté 38 mil en almuerzo", "mi tarjeta es azul", "cuánto debo en la tarjeta", "compras", "hola jarvis", "mi tarjeta: azul"] {
            #expect(TextImport.parse(q, today: hoy) == nil, "«\(q)»")
        }
    }

    @Test("una línea que no entiende se salta, no inventa")
    func lineaRota() {
        let r = TextImport.parse("compras de la tarjeta: esto no es una compra; 1 nov 02:52 Tienda Uno $3.200; 99 xyz 10:00 Rara $1.000", today: hoy)
        #expect(r?.purchases.map(\.merchant) == ["Tienda Uno"])
    }
}

@Suite("Juntar capturas que se repiten")
struct JuntarCapturasTests {
    let cal = Calendar.current

    @Test("la misma compra en dos capturas cuenta una vez, y toma la fecha de la captura donde se veía")
    func solapan() {
        let sinFecha = CardPurchase(merchant: "Restaurante Uno", amount: 15_800, minutes: 20 * 60 + 34, day: nil, pending: false)
        let conFecha = CardPurchase(merchant: "Restaurante Uno", amount: 15_800, minutes: 20 * 60 + 34, day: dia(7), pending: false)
        let otra = CardPurchase(merchant: "Tienda Dos", amount: 6_500, minutes: 22 * 60 + 11, day: dia(7), pending: false)
        let r = CardImport.merge([[sinFecha], [conFecha, otra]])
        #expect(r.expenses.count == 2 && r.undated == 0 && r.pending == 0)
        #expect(r.expenses.map(\.note) == ["Restaurante Uno", "Tienda Dos"])
        #expect(r.expenses.first.map { cal.component(.day, from: $0.date) } == 7)
        #expect(r.expenses.allSatisfy { $0.source == "Tarjeta" })
    }

    @Test("«En proceso» y las compras sin fecha NO se cuentan, pero se avisa")
    func avisos() {
        let enProceso = CardPurchase(merchant: "Persona", amount: 72_000, minutes: 13 * 60, day: dia(19), pending: true)
        let huerfana = CardPurchase(merchant: "Misteriosa", amount: 1_000, minutes: 9 * 60, day: nil, pending: false)
        let buena = CardPurchase(merchant: "Tienda", amount: 5_000, minutes: 10 * 60, day: dia(18), pending: false)
        let r = CardImport.merge([[enProceso, huerfana, buena]])
        #expect(r.expenses.count == 1 && r.pending == 1 && r.undated == 1)
    }

    @Test("el mismo comercio, monto y hora en DOS días distintos son dos compras")
    func dosDias() {
        let a = CardPurchase(merchant: "Tienda", amount: 5_000, minutes: 10 * 60, day: dia(18), pending: false)
        let b = CardPurchase(merchant: "Tienda", amount: 5_000, minutes: 10 * 60, day: dia(12), pending: false)
        #expect(CardImport.merge([[a], [b]]).expenses.count == 2)
    }
}

@Suite("Categorías de los comercios de la tarjeta")
struct ComerciosTests {
    @Test("mercado, salud, ocio y comida por el nombre del comercio")
    func categorias() {
        #expect(ExpenseCategory.guess("Oxxo Foresta Norte") == .mercado)
        #expect(ExpenseCategory.guess("Tienda D1 Armenia Alam") == .mercado)
        #expect(ExpenseCategory.guess("Farmatodo Centenario") == .salud)
        #expect(ExpenseCategory.guess("Royal Films Calima") == .ocio)
        #expect(ExpenseCategory.guess("Armenia") == .comida)
        #expect(ExpenseCategory.guess("Bold Sa*Exotica") == .comida)
        #expect(ExpenseCategory.guess("Tu Peludito Armenia") == .otros)
        // Lo de siempre sigue igual:
        #expect(ExpenseCategory.guess("uber al centro") == .transporte)
        #expect(ExpenseCategory.guess("almuerzo") == .comida)
    }
}

@Suite("Tu plata: lo que contesta Jarvis")
struct DineroTests {
    let libro = DineroBook(
        tarjeta: CardSummary(deuda: 473_670, cupo: 1_454_330, corteDia: 28, corteMes: 11),
        cajitas: [Cajita(name: "Fondo de emergencia - NO TOCAR", saldo: 100_122.52), Cajita(name: "Ahorro metas", saldo: 100_122.52), Cajita(name: "Mes", saldo: 720_525.36)],
        actualizado: hoy)

    func r(_ q: String) -> String? { DineroAnswers.answer(q, book: libro, now: hoy) }

    @Test("en general: ahorro, deuda, cupo, corte y lo que quedaría en limpio")
    func general() {
        let a = r("¿cuánto tengo en general?")
        #expect(a?.contains("$920.770") == true && a?.contains("$473.670") == true && a?.contains("$1.454.330") == true)
        #expect(a?.contains("28 de noviembre") == true && a?.contains("$447.100") == true)      // 920.770 − 473.670
    }

    @Test("ahorro, cajita por cajita, deuda, cupo y corte")
    func preguntas() {
        #expect(r("cuánto tengo ahorrado")?.contains("Mes $720.525") == true)
        #expect(r("cuánto tengo en metas")?.contains("Ahorro metas") == true && r("cuánto tengo en metas")?.contains("$100.123") == true)
        #expect(r("cuánto tengo en el mes")?.contains("$720.525") == true)
        #expect(r("cuánto tengo en el fondo de emergencia")?.contains("Fondo de emergencia") == true)
        #expect(r("cuánto debo en la tarjeta")?.contains("$473.670") == true)
        #expect(r("cuánto cupo me queda")?.contains("$1.454.330") == true)
        #expect(r("cuándo corta la tarjeta")?.contains("en 8 días") == true)
    }

    @Test("lo que no es de tu plata no lo contesta, y sin datos pide las capturas")
    func otras() {
        #expect(r("¿qué tengo hoy?") == nil && r("cuánto he gastado este mes") == nil && r("gasté 38 mil en almuerzo") == nil)
        #expect(DineroAnswers.answer("cuánto tengo ahorrado", book: DineroBook(), now: hoy)?.contains("Arrástreme") == true)
    }

    @Test("avisa si lo anotado es viejo")
    func viejo() {
        var v = libro
        v.actualizado = Calendar.current.date(byAdding: .day, value: -10, to: hoy)
        #expect(DineroAnswers.answer("cuánto debo en la tarjeta", book: v, now: hoy)?.contains("arrástreme capturas nuevas") == true)
    }

    @Test("el libro se guarda y se lee igual")
    func archivo() {
        let leido = libro.encoded().flatMap { DineroBook.decode($0) }
        #expect(leido == libro)
    }
}

@Suite("Hablarle de la tarjeta: «corta el 28, avísame dos días antes»")
struct TarjetaHabladaTests {
    @Test("tus frases reales de la captura")
    func fraseReal() {
        let uno = "Que mi fecha de corte de la tarjeta de crédito es el 28 de noviembre entonces necesito que lo tengas en tu registro para poder avisarme dos días antes de esa fecha que tengo que pagar mi tarjeta de crédito"
        #expect(CardTalk.parse(uno) == .setCut(day: 28, daysBefore: 2))
        let dos = "Por eso ya vine necesito que sea como un recordatorio así como los que ya tenemos estipulados como el de iCloud y eso necesito que lo establezcas también para esa tarjeta de crédito"
        #expect(CardTalk.parse(dos) == .enableReminder(daysBefore: nil))
    }

    @Test("otras formas de decirlo")
    func formas() {
        #expect(CardTalk.parse("mi tarjeta corta el 15, avísame tres días antes") == .setCut(day: 15, daysBefore: 3))
        #expect(CardTalk.parse("la fecha de corte de mi tarjeta es el día 5") == .setCut(day: 5, daysBefore: nil))
        #expect(CardTalk.parse("hazme un recordatorio de la tarjeta de crédito, avísame 1 día antes") == .enableReminder(daysBefore: 1))
    }

    @Test("las preguntas y lo que no es de la tarjeta no se toman como órdenes")
    func noOrden() {
        for q in ["¿cuándo corta mi tarjeta?", "cuándo corta la tarjeta", "cuánto debo en la tarjeta", "tengo que pagar el recibo el 28", "avísame mañana de la reunión",
                  "gasté 38 mil con la tarjeta", "mi tarjeta es azul"] {
            #expect(CardTalk.parse(q) == nil, "«\(q)»")
        }
    }

    @Test("el día suelto como respuesta a «¿qué día corta?»")
    func diaSuelto() {
        #expect(CardTalk.plainDay("el 28") == 28 && CardTalk.plainDay("28") == 28 && CardTalk.plainDay("el día 5") == 5)
        #expect(CardTalk.plainDay("hola jarvis") == nil && CardTalk.plainDay("mañana voy a ir al gym el 28 de noviembre con mis amigos") == nil)
    }

    @Test("se repite TODOS los meses (diciembre, enero y un mes corto)")
    func cadaMes() {
        let libro = DineroBook(corte: CorteRecordatorio(dia: 28))
        #expect(libro.nextCut(from: hoy) == dia(28))
        #expect(libro.nextCut(from: dia(29)) == dia(28, 12))
        #expect(libro.nextCut(from: dia(5, 1, 2027)) == dia(28, 1, 2027))      // no se queda pegado a noviembre
        #expect(DineroBook(corte: CorteRecordatorio(dia: 31)).nextCut(from: dia(10, 2, 2027)) == dia(28, 2, 2027))   // febrero: el último día
        #expect(DineroBook().nextCut(from: hoy) == nil)
    }

    @Test("avisa desde 2 días antes y hasta el día del corte; ni antes ni después")
    func ventana() {
        let libro = DineroBook(tarjeta: CardSummary(deuda: 473_670, corteDia: 28, corteMes: 11), corte: CorteRecordatorio(dia: 28, avisoDias: 2))
        #expect(libro.cutNotice(now: dia(25)) == nil)
        #expect(libro.cutNotice(now: dia(26))?.contains("en 2 días") == true && libro.cutNotice(now: dia(26))?.contains("$473.670") == true)
        #expect(libro.cutNotice(now: dia(27))?.contains("mañana") == true)
        #expect(libro.cutNotice(now: dia(28))?.contains("hoy") == true && libro.cutNotice(now: dia(28))?.contains("No olvide pagarla") == true)
        #expect(libro.cutNotice(now: dia(29)) == nil)
        var tres = libro; tres.corte = CorteRecordatorio(dia: 28, avisoDias: 3)
        #expect(tres.cutNotice(now: dia(25))?.contains("en 3 días") == true)
    }

    @Test("sin capturas de la tarjeta también funciona, y un archivo viejo sin «corte» se lee igual")
    func soloElCorte() {
        let libro = DineroBook(corte: CorteRecordatorio(dia: 28))
        #expect(libro.cutNotice(now: dia(26))?.contains("corta en 2 días") == true && libro.cutNotice(now: dia(26))?.contains("Debe") == false)
        #expect(DineroAnswers.answer("cuándo corta la tarjeta", book: libro, now: hoy)?.contains("28 de noviembre") == true)
        #expect(libro.encoded().flatMap { DineroBook.decode($0) } == libro)
        let viejo = #"{"cajitas":[],"actualizado":"2026-11-20T12:00:00Z"}"#.data(using: .utf8)!
        #expect(DineroBook.decode(viejo)?.corte == nil)
    }
}

@Suite("La tarjeta de confirmación de compras")
struct TarjetaComprasTests {
    @Test("dice cuántas, el total y los avisos")
    func lineas() {
        let d = [ExpenseDraft(amount: 23_000, category: .mercado, note: "Tienda Uno", date: dia(1), source: "Tarjeta"),
                 ExpenseDraft(amount: 15_800, category: .comida, note: "Armenia", date: dia(7), source: "Tarjeta")]
        let p = Proposal.importExpenses(d, notes: "No cuento 1 en proceso.")
        #expect(p.headline == "Anotar 2 compras de la tarjeta" && p.command.isEmpty)
        #expect(p.lines.contains("Total: $38.800") && p.lines.last == "No cuento 1 en proceso.")
        #expect(p.lines.contains { $0.contains("Tienda Uno") && $0.contains("$23.000") && $0.contains("Mercado") })
    }
}
