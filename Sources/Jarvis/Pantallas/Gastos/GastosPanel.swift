import SwiftUI
import Charts
import JarvisCore

/// Módulo Gastos (mockups aprobados por Diego, 30-nov-2026): un héroe (lo que puedes gastar), tres cifras que se abren
/// (Cajitas, Tarjeta de crédito, Este mes) y una sola vista a la vez debajo (Movimientos, Cajitas, Tarjeta de crédito o Este mes).
/// Los gastos se anotan hablando o escribiéndole a Jarvis («gasté 38 mil en almuerzo» → tarjeta → Confirmar); aquí solo se miran.
struct GastosPanel: View {
    @ObservedObject var model: AppModel
    @Environment(\.uiScale) private var uiScale

    enum Tab: String {
        case movimientos = "Movimientos", cajitas = "Cajitas", tarjeta = "Tarjeta de crédito", mes = "Este mes"
    }
    @State private var tab: Tab = .movimientos

    private static let monthName: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "LLLL 'de' yyyy"
        return f
    }()
    private static let shortDate: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "d 'de' MMMM"
        return f
    }()

    private func pesos(_ v: Double) -> String { Pesos.format(Int(v.rounded())) }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { _ in
            let now = Clock.now
            let book = model.gastos.book
            let stats = ExpenseStats.month(book.gastos, now: now)
            let plata = model.dinero.book
            VStack(alignment: .leading, spacing: 22 * uiScale) {
                header(now: now).staggered(0)
                hero(stats: stats, budget: book.presupuesto).staggered(1)
                statsRow(plata, stats: stats, now: now).staggered(2)
                VStack(alignment: .leading, spacing: 14 * uiScale) {
                    tabs(plata)
                    detail(plata: plata, book: book, stats: stats, now: now)
                        .frame(maxHeight: .infinity)
                }
                .frame(maxHeight: .infinity)
                .staggered(3)
            }
            .padding(.top, 6)
        }
    }

    // MARK: Encabezado

    private func header(now: Date) -> some View {
        let m = Self.monthName.string(from: now)
        return HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 4) {
                Text(m.prefix(1).uppercased() + m.dropFirst()).jfont(14).foregroundStyle(Theme.textDim)
                Text("Gastos").jfont(34, .semibold).foregroundStyle(Theme.text)
            }
            Spacer()
            Text("Anote hablando o escribiendo: «gasté 38 mil en almuerzo»").jfont(14).foregroundStyle(Theme.textDim)
                .padding(.bottom, 6)
        }
    }

    // MARK: El héroe

    private func hero(stats: MonthStats, budget: Int?) -> some View {
        let libre = model.disponible
        return HStack(alignment: .bottom, spacing: 48) {
            VStack(alignment: .leading, spacing: 6) {
                if let libre {
                    Text("Disponible para gastar").jfont(15).foregroundStyle(Theme.text2)
                    Text(pesos(libre.disponible))
                        .jfont(76, .semibold)
                        .foregroundStyle(libre.disponible < 0 ? Theme.red : Theme.text)
                        .lineLimit(1).minimumScaleFactor(0.6)
                    Text(heroNote(libre)).jfont(16).foregroundStyle(Theme.text2)
                } else {
                    Text("Gastado este mes").jfont(15).foregroundStyle(Theme.text2)
                    Text(Pesos.format(stats.total)).jfont(76, .semibold).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
                    Text(stats.count == 1 ? "1 movimiento" : "\(stats.count) movimientos").jfont(16).foregroundStyle(Theme.text2)
                }
            }
            Spacer(minLength: 0)
            // Se compara contra lo que ENTRÓ este mes (todos los ingresos anotados); si no hay ingresos anotados, contra el presupuesto fijo.
            let cal = Calendar.current
            let entro = Int(model.gastos.book.ingresos.filter { cal.isDate($0.fecha, equalTo: Clock.now, toGranularity: .month) }.reduce(0) { $0 + $1.monto })
            if entro > 0 { budgetBlock(spent: stats.total, budget: entro, label: "de lo que entró").frame(width: 340 * uiScale) }
            else if let b = budget, b > 0 { budgetBlock(spent: stats.total, budget: b, label: "de su presupuesto").frame(width: 340 * uiScale) }
        }
        .padding(.horizontal, 4)
    }

    private func heroNote(_ l: Disponible) -> String {
        var parts: [String] = []
        if let cobro = l.cobro { parts.append("hasta el cobro, \(Self.shortDate.string(from: cobro))") }
        if let porDia = l.porDia { parts.append("máx. \(pesos(porDia)) por día") }
        if l.cuenta > 0 { parts.append("incluye \(pesos(l.cuenta)) sueltos en cuentas") }
        return parts.isEmpty ? (l.disponible > 0 ? "" : "Sin plata disponible") : parts.joined(separator: " · ")
    }

    private func budgetBlock(spent: Int, budget: Int, label: String) -> some View {
        let over = spent - budget
        return VStack(alignment: .leading, spacing: 10) {
            Text(over > 0 ? "Gastó \(Pesos.format(over)) más \(label)" : "Le quedan \(Pesos.format(-over)) \(label)")
                .jfont(15).foregroundStyle(over > 0 ? Theme.red : Theme.text2)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.10))
                    Capsule().fill(over > 0 ? Theme.red : Theme.cyan).frame(width: g.size.width * min(1, CGFloat(spent) / CGFloat(max(budget, 1))))
                }
            }
            .frame(height: 6)
            Text("Gastado \(Pesos.format(spent)) de \(Pesos.format(budget)) \(label == "de lo que entró" ? "que entraron" : "")").jfont(13).foregroundStyle(Theme.textDim)
        }
        .padding(.bottom, 6)
    }

    // MARK: Las tres cifras (se abren)

    private func statsRow(_ plata: DineroBook, stats: MonthStats, now: Date) -> some View {
        let avg = stats.count > 0 ? "promedio \(Pesos.format(stats.average)) al día" : "nada anotado todavía"
        var items: [(Tab, String, String, String)] = []
        if !plata.cajitas.isEmpty {
            items.append((.cajitas, "Cajitas", pesos(plata.ahorrado), plata.cajitas.map { $0.name.components(separatedBy: " - ")[0] }.joined(separator: " · ")))
        }
        if let t = plata.tarjeta {
            let corte = plata.nextCut(from: now).map { " · corta el \(Self.shortDate.string(from: $0))" } ?? ""
            items.append((.tarjeta, "Tarjeta de crédito", t.cupo.map { "Cupo \(pesos($0))" } ?? "Debe \(pesos(t.deuda))", "Deuda \(pesos(t.deuda))\(corte)"))
        }
        items.append((.mes, "Este mes", Pesos.format(stats.total), "Hoy \(Pesos.format(stats.today)) · \(avg)"))
        return HStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { i, it in
                statButton(it.0, title: it.1, value: it.2, note: it.3, first: i == 0)
            }
        }
        .overlay(alignment: .top) { Rectangle().fill(Theme.stroke).frame(height: 1) }
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.stroke).frame(height: 1) }
    }

    private func statButton(_ t: Tab, title: String, value: String, note: String, first: Bool) -> some View {
        let selected = tab == t
        return Button { withAnimation(.smooth(duration: 0.3)) { tab = t } } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(title).jfont(13).foregroundStyle(selected ? Theme.text : Theme.textDim)
                    Spacer()
                    Image(systemName: "chevron.right").jfont(10, .semibold).foregroundStyle(Theme.textDim)
                }
                Text(value).jfont(26, .semibold).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
                Text(note).jfont(13).foregroundStyle(Theme.textDim).lineLimit(1)
            }
            .padding(.vertical, 16).padding(.horizontal, first ? 4 : 22)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(selected ? Color.white.opacity(0.04) : .clear)
            .overlay(alignment: .bottom) { Rectangle().fill(selected ? Theme.cyan : .clear).frame(height: 2) }
            .overlay(alignment: .leading) { if !first { Rectangle().fill(Theme.stroke).frame(width: 1) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title): \(value). Abrir detalle")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: Pestañas

    private func tabs(_ plata: DineroBook) -> some View {
        var all: [Tab] = [.movimientos]
        if !plata.cajitas.isEmpty { all.append(.cajitas) }
        if plata.tarjeta != nil { all.append(.tarjeta) }
        all.append(.mes)
        return HStack(spacing: 2) {
            ForEach(all, id: \.rawValue) { t in
                Button { withAnimation(.smooth(duration: 0.3)) { tab = t } } label: {
                    Text(t.rawValue)
                        .jfont(14, tab == t ? .semibold : .regular)
                        .padding(.horizontal, 16).padding(.vertical, 8)
                        .background(Capsule().fill(tab == t ? Theme.ink : .clear))
                        .foregroundStyle(tab == t ? Theme.onInk : Theme.text2)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(tab == t ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Capsule().fill(Theme.surface))
        .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))
        .fixedSize()
    }

    // MARK: Lo que se ve debajo (una sola cosa a la vez)

    @ViewBuilder
    private func detail(plata: DineroBook, book: GastoBook, stats: MonthStats, now: Date) -> some View {
        switch tab {
        case .movimientos:
            ActivityCard(gastos: book.gastos, now: now)
        case .cajitas:
            if plata.cajitas.isEmpty { emptyHint("Todavía no anotó sus cajitas.") } else { CajitasCard(cajitas: plata.cajitas) }
        case .tarjeta:
            if let t = plata.tarjeta {
                TarjetaCard(tarjeta: t, corte: plata.nextCut(from: now), now: now)
            } else { emptyHint("Todavía no anotó su tarjeta de crédito.") }
        case .mes:
            HStack(spacing: 16) {
                RhythmCard(days: ExpenseStats.lastDays(14, book.gastos, now: now), now: now)
                CategoryShareCard(stats: stats)
                    .frame(width: 320 * uiScale)
            }
        }
    }

    private func emptyHint(_ text: String) -> some View {
        Text(text).jfont(15).foregroundStyle(Theme.textDim)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .glass()
    }
}
