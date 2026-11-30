import SwiftUI
import JarvisCore

// MARK: - Tus 3 cajitas, la tarjeta de crédito y lo disponible (diseño aprobado por Diego, 22-nov-2026)
// Solo dibujan: los números salen de `DineroBook` y `Presupuesto` (JarvisCore). Nada se escribe desde aquí.

/// Colores de cada cajita: Mes (celeste), Ahorro metas (violeta), Fondo de emergencia (ámbar); otras, gris.
enum CajitaPalette {
    // Tonos apagados y de brillo parecido, para que varias cajitas juntas se lean como una familia y no como confeti.
    // Una sola gama de Luz (más claro = la cajita para gastar); la deuda sí lleva Atención.
    static let mes = Theme.ramp[0]
    static let ahorro = Theme.ramp[2]
    static let emergencia = Theme.ramp[4]
    static let otra = Theme.ramp[5]
    static let deuda = Theme.red

    static func color(_ role: CajitaRole?) -> Color {
        switch role {
        case .mes: return mes
        case .ahorro: return ahorro
        case .emergencia: return emergencia
        case nil: return otra
        }
    }
}

// MARK: Tus 3 cajitas

struct CajitasCard: View {
    let cajitas: [Cajita]
    @State private var grown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Row: Identifiable {
        let id: Int
        let name: String
        let note: String
        let color: Color
        let saldo: Double
        let order: Int
    }

    private var rows: [Row] {
        cajitas.enumerated().map { i, c in
            let role = Presupuesto.role(of: c)
            let (name, note, order): (String, String, Int) = {
                switch role {
                case .mes: return ("Mes", "para gastar este mes", 0)
                case .ahorro: return ("Ahorro metas", "para lo que viene", 1)
                case .emergencia: return ("Fondo de emergencia", "NO TOCAR", 2)
                case nil: return (c.name, "otra cajita", 3)
                }
            }()
            return Row(id: i, name: name, note: note, color: CajitaPalette.color(role), saldo: c.saldo, order: order)
        }.sorted { ($0.order, $0.id) < ($1.order, $1.id) }
    }

    var body: some View {
        let list = rows
        let total = max(list.reduce(0) { $0 + $1.saldo }, 1)
        DashCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(list.count == 3 ? "Tus 3 cajitas" : "Tus cajitas").jfont(16, .medium).foregroundStyle(Theme.text)
                        Text("Repartido como usted lo divide").jfont(12).foregroundStyle(Theme.textDim).lineLimit(1)
                    }
                    Spacer(minLength: 12)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Total en cajitas").jfont(12).foregroundStyle(Theme.textDim)
                        Text(Pesos.format(Int(total.rounded()))).jfont(28, .medium).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
                // El reparto de un vistazo: un tramo por cajita.
                GeometryReader { geo in
                    let gap: CGFloat = 4
                    let usable = geo.size.width - gap * CGFloat(max(list.count - 1, 0))
                    HStack(spacing: gap) {
                        ForEach(list) { r in
                            Capsule().fill(r.color)
                                .frame(width: max(8, usable * CGFloat(r.saldo / total)))
                        }
                    }
                }
                .frame(height: 12)
                .accessibilityHidden(true)

                VStack(spacing: 0) {
                    ForEach(list) { r in
                        let pct = Int((r.saldo / total * 100).rounded())
                        HStack(spacing: 12) {
                            Circle().fill(r.color).frame(width: 9, height: 9)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(r.name).jfont(15, .medium).foregroundStyle(Theme.text).lineLimit(1)
                                Text(r.note).jfont(12).foregroundStyle(Theme.textDim).lineLimit(1)
                            }
                            Spacer(minLength: 8)
                            VStack(alignment: .leading, spacing: 4) {
                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Theme.surfaceSoft)
                                        Capsule().fill(r.color)
                                            .frame(width: grown || reduceMotion ? max(4, geo.size.width * CGFloat(r.saldo / total)) : 4)
                                            .animation(reduceMotion ? nil : .spring(response: 0.75, dampingFraction: 0.85).delay(0.3), value: grown)
                                    }
                                }
                                .frame(height: 6)
                                Text("\(pct) % del total").jfont(11).foregroundStyle(Theme.textDim)
                            }
                            .frame(width: 84)
                            Text(Pesos.format(Int(r.saldo.rounded()))).jfont(17, .medium).foregroundStyle(Theme.text)
                                .frame(width: 112, alignment: .trailing).lineLimit(1).minimumScaleFactor(0.75)
                        }
                        .frame(minHeight: 54, maxHeight: .infinity)
                        .overlay(alignment: .top) { Rectangle().fill(Theme.stroke).frame(height: 1) }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .onAppear { grown = true }
        }
    }
}

// MARK: Tarjeta de crédito

struct TarjetaCard: View {
    let tarjeta: CardSummary
    /// Próximo corte (nil si no se sabe).
    let corte: Date?
    let now: Date
    /// En franja: todo en horizontal y la barra del cupo acostada (para columnas anchas y poco alto).
    var compact = false

    private static let longDay: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "d 'de' MMMM"
        return f
    }()

    private var subtitle: String {
        guard let corte else { return "Sin fecha de corte anotada" }
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: now), to: corte).day ?? 0
        let when = days <= 0 ? "hoy" : days == 1 ? "mañana" : "en \(days) días"
        return "Corta el \(Self.longDay.string(from: corte)) · \(when)"
    }

    /// La franja horizontal: título y corte arriba, deuda y cupo en fila, y la barra del cupo acostada debajo.
    private var strip: some View {
        let deuda = max(tarjeta.deuda, 0)
        let libre = tarjeta.cupo.map { max($0, 0) }
        let total = libre.map { deuda + $0 }
        return DashCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Tarjeta de crédito").jfont(16, .medium).foregroundStyle(Theme.text)
                    Spacer(minLength: 8)
                    Text(subtitle).jfont(12).foregroundStyle(Theme.textDim).lineLimit(1)
                }
                HStack(alignment: .bottom, spacing: 28) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Deuda total").jfont(12).foregroundStyle(Theme.textDim)
                        Text(Pesos.format(Int(deuda.rounded()))).jfont(24, .medium).foregroundStyle(Theme.text).lineLimit(1)
                    }
                    if let libre {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Cupo disponible").jfont(12).foregroundStyle(Theme.textDim)
                            Text(Pesos.format(Int(libre.rounded()))).jfont(24, .medium).foregroundStyle(Theme.green).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                    if let total, total > 0 {
                        Text("usa el \(Int((deuda / total * 100).rounded())) % del cupo")
                            .jfont(12).foregroundStyle(Theme.textDim).lineLimit(1)
                    }
                }
                if let libre, let total, total > 0 {
                    GeometryReader { geo in
                        let gap: CGFloat = 3
                        let w = geo.size.width - gap
                        HStack(spacing: gap) {
                            Capsule().fill(Theme.green).frame(width: max(8, w * CGFloat(libre / total)))
                            Capsule().fill(CajitaPalette.deuda).frame(width: max(8, w * CGFloat(deuda / total)))
                        }
                    }
                    .frame(height: 10)
                    .accessibilityLabel("Cupo: \(Int((libre / total * 100).rounded())) % disponible, \(Int((deuda / total * 100).rounded())) % usado")
                }
                HStack(spacing: 14) {
                    legend(Theme.green, "Cupo disponible")
                    legend(CajitaPalette.deuda, "Lo que debe")
                }
            }
        }
    }

    var body: some View {
        if compact { strip } else { tall }
    }

    private var tall: some View {
        let deuda = max(tarjeta.deuda, 0)
        let libre = tarjeta.cupo.map { max($0, 0) }
        let total = libre.map { deuda + $0 }
        return DashCard {
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Tarjeta de crédito").jfont(16, .medium).foregroundStyle(Theme.text)
                    Text(subtitle).jfont(12).foregroundStyle(Theme.textDim)
                }
                HStack(alignment: .top, spacing: 18) {
                    VStack(alignment: .leading, spacing: 4) {
                        Spacer(minLength: 0)
                        Text("Deuda total").jfont(12).foregroundStyle(Theme.textDim)
                        Text(Pesos.format(Int(deuda.rounded()))).jfont(28, .medium).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
                        if let libre {
                            Text("Cupo disponible").jfont(12).foregroundStyle(Theme.textDim).padding(.top, 8)
                            Text(Pesos.format(Int(libre.rounded()))).jfont(18, .medium).foregroundStyle(Theme.green).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        if let total, total > 0 {
                            Text("Está usando el \(Int((deuda / total * 100).rounded())) % de su cupo de \(Pesos.format(Int(total.rounded())))")
                                .jfont(12).foregroundStyle(Theme.textDim).lineLimit(2).padding(.top, 8)
                        }
                        Spacer(minLength: 0)
                    }
                    Spacer(minLength: 0)
                    if let libre, let total, total > 0 {
                        // La barra del banco: arriba lo que queda de cupo (verde), abajo lo que debe (azul).
                        GeometryReader { geo in
                            let gap: CGFloat = 3
                            let h = geo.size.height - gap
                            VStack(spacing: gap) {
                                RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.green)
                                    .frame(height: max(6, h * CGFloat(libre / total)))
                                RoundedRectangle(cornerRadius: 8, style: .continuous).fill(CajitaPalette.deuda)
                                    .frame(height: max(6, h * CGFloat(deuda / total)))
                            }
                        }
                        .frame(width: 16)
                        .accessibilityLabel("Cupo: \(Int((libre / total * 100).rounded())) % disponible, \(Int((deuda / total * 100).rounded())) % usado")
                    }
                }
                HStack(spacing: 14) {
                    legend(Theme.green, "Cupo disponible")
                    legend(CajitaPalette.deuda, "Lo que debe")
                }
            }
        }
    }

    private func legend(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 9, height: 9)
            Text(text).jfont(12).foregroundStyle(Theme.textDim)
        }
    }
}

// MARK: Disponible para gastar

enum AvailableKPI {
    private static let shortDay: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "d MMM"
        return f
    }()

    /// «Disponible para gastar $33.100 · máx. $5.517 por día hasta el cobro (28 nov)». Rojo si ya no alcanza.
    static func card(_ d: Disponible, hero: Bool = false) -> KPICard {
        let pesos: (Double) -> String = { Pesos.format(Int($0.rounded())) }
        let ok = d.disponible > 0
        var note: String
        if !ok { note = "ya no alcanza · mejor no gastar más" }
        else if let porDia = d.porDia, let cobro = d.cobro { note = "máx. \(pesos(porDia)) por día hasta el cobro (\(shortDay.string(from: cobro)))" }
        else { note = "de \(pesos(d.mes)) en la cajita Mes" }
        return KPICard(title: "Disponible para gastar", value: Pesos.format(Int(d.disponible.rounded())), amount: d.disponible, format: pesos,
                       note: note, noteColor: ok ? Theme.textDim : Theme.red, valueColor: ok ? Theme.green : Theme.red,
                       valueSize: hero ? 40 : nil)
    }
}

// MARK: Marcas del cobro y del corte en la gráfica del mes

struct ChartMarker: Hashable {
    let day: Int
    let label: String

    /// «28 · cobro y corte de la tarjeta» (o dos marcas si caen en días distintos).
    static func from(_ book: DineroBook) -> [ChartMarker] {
        switch (book.cobroDia, book.corteDia) {
        case let (c?, k?) where c == k: return [ChartMarker(day: c, label: "\(c) · cobro y corte de la tarjeta")]
        case let (c?, k?): return [ChartMarker(day: c, label: "\(c) · cobro"), ChartMarker(day: k, label: "\(k) · corte de la tarjeta")]
        case let (c?, nil): return [ChartMarker(day: c, label: "\(c) · cobro")]
        case let (nil, k?): return [ChartMarker(day: k, label: "\(k) · corte de la tarjeta")]
        default: return []
        }
    }
}
