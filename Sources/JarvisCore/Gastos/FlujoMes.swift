import Foundation

/// Cómo va el mes: lo que ha ENTRADO y lo que ha SALIDO, día a día y acumulado (para la gráfica del Inicio). Puro: recibe gastos
/// e ingresos ya cargados. Los gastos cuentan en el día real de la compra (`diaReal`); los ingresos, en el día en que entraron.
public struct FlujoDia: Equatable, Identifiable {
    public var id: Int { day }
    public let day: Int            // 1…31
    public let entro: Int          // acumulado hasta ese día
    public let salio: Int          // acumulado hasta ese día
}

public struct FlujoMes: Equatable {
    public let dias: [FlujoDia]    // del día 1 hasta hoy (nunca el futuro)
    public let entro: Int
    public let salio: Int
    public var queda: Int { entro - salio }
    public let daysInMonth: Int

    public static func build(gastos: [Gasto], ingresos: [Ingreso], now: Date, calendar cal: Calendar = .current) -> FlujoMes {
        let today = cal.component(.day, from: now)
        let total = cal.range(of: .day, in: .month, for: now)?.count ?? 30
        var in_ = [Int](repeating: 0, count: total + 1), out = [Int](repeating: 0, count: total + 1)
        for g in gastos where cal.isDate(g.diaReal, equalTo: now, toGranularity: .month) { out[cal.component(.day, from: g.diaReal)] += g.monto }
        for i in ingresos where cal.isDate(i.fecha, equalTo: now, toGranularity: .month) { in_[cal.component(.day, from: i.fecha)] += i.monto }
        var a = 0, b = 0
        var dias: [FlujoDia] = []
        for d in 1...max(1, today) where d <= total {
            a += in_[d]; b += out[d]
            dias.append(FlujoDia(day: d, entro: a, salio: b))
        }
        return FlujoMes(dias: dias, entro: a, salio: b, daysInMonth: total)
    }
}
