import Foundation
import JarvisCore

/// JARVIS_SELFTEST=agente JARVIS_SIN_ABRIR=1: frases reales contra Claude (necesita internet y gasta unos centavos). No abre nada
/// de verdad ni escribe en tus datos: solo imprime qué razonó y qué haría.
@MainActor
enum AgenteTest {
    static func run() async {
        setvbuf(stdout, nil, _IONBF, 0)   // que cada línea salga al momento
        let m = AppModel()
        m.life = LifeFile.load()
        m.tasks.life = m.life
        m.tasks.load()
        await m.calendar.load()
        print("navegador predeterminado: \(AppModel.defaultBrowserName ?? "?") | apps: \(AppModel.installedAppNames().count) | agente disponible: \(m.agentAvailable)\n")
        var fallos = 0
        func check(_ ok: Bool, _ text: String) { print((ok ? "  ok  " : "  MAL ") + text); if !ok { fallos += 1 } }

        func decir(_ frase: String) async -> (texto: [String], tarjetas: [Proposal], abierto: [String], segundos: Int) {
            RoutineConfig.abiertoEnPruebas = []
            let n = m.chat.count
            let t0 = Date()
            m.input = frase
            m.sendMessage(byVoice: false)
            for _ in 0..<600 {                          // hasta 2 min
                try? await Task.sleep(nanoseconds: 200_000_000)
                if !AppModel.agentBusy, m.chat.count > n + 1 { break }
            }
            try? await Task.sleep(nanoseconds: 600_000_000)
            let nuevos = Array(m.chat.dropFirst(n + 1)).filter { !$0.silent }
            return (nuevos.map(\.text).filter { !$0.isEmpty }, nuevos.compactMap(\.proposal), RoutineConfig.abiertoEnPruebas, Int(Date().timeIntervalSince(t0)))
        }

        var r = await decir("abre youtube")
        print("  «abre youtube» → \(r.texto) | abre \(r.abierto) | \(r.segundos) s")
        check(r.abierto.contains { $0.contains("youtube.com") }, "abre YouTube (https) en el navegador")

        r = await decir("ponme música relajante en youtube")
        print("  «música relajante» → \(r.texto) | abre \(r.abierto)")
        check(r.abierto.contains { $0.contains("youtube.com") && $0 != "playlist" }, "arma una URL de YouTube para buscar (no la playlist de Spotify)")

        r = await decir("abre spotify y también la calculadora")
        print("  «spotify y calculadora» → \(r.texto) | abre \(r.abierto)")
        check(r.abierto.count == 2, "abre las dos apps")

        r = await decir("recuérdame llamar a mi mamá mañana a las 5 de la tarde")
        print("  «llamar a mamá» → \(r.texto) | tarjetas \(r.tarjetas.map { "\($0.kind) \($0.title ?? "") \($0.due ?? "")" })")
        check(r.tarjetas.first?.kind == .create, "crea una tarjeta de tarea (sin guardarla)")

        r = await decir("qué opinas, ¿es mejor estudiar de noche o de mañana?")
        print("  «estudiar» → \(r.texto)")
        check(!r.texto.isEmpty && r.tarjetas.isEmpty && r.abierto.isEmpty, "contesta razonando, sin acciones")

        r = await decir("cuánta plata me queda para la semana")
        print("  «plata» → \(r.texto)")
        check(!r.texto.isEmpty, "contesta con sus datos locales (a Claude no se le mandó la plata)")

        print(fallos == 0 ? "\nTODO BIEN: el agente razona y ejecuta lo acordado" : "\nMAL: \(fallos) comprobación(es) fallaron")
        fflush(stdout)
        exit(fallos == 0 ? 0 : 1)
    }
}
