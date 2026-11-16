import Foundation
import Testing
@testable import JarvisCore

@Suite("Leer tareas de Recordatorios")
struct TaskParserTests {
    let vault = """
    # Recordatorios
    ## Lista: Personal
    - [ ] Pagar el recibo (vence: 2026-11-16 08:00) (prioridad: alta) - notas: llevar efectivo⏎ventanilla 3 [id:x-apple-reminder://AAA]
    - [x] Comprar café [id:x-apple-reminder://BBB]
    ## Lista: Trabajo
    - [ ] Informe sin fecha [id:x-apple-reminder://CCC]
    """

    @Test("lee título, fecha, prioridad, notas, lista y estado")
    func lee() {
        let t = TaskParser.parse(vault)
        #expect(t.count == 3)
        #expect(t[0].title == "Pagar el recibo")
        #expect(t[0].due == fecha(2026, 11, 16, 8, 0))
        #expect(t[0].priority == "alta" && t[0].high)
        #expect(t[0].notes == "llevar efectivo · ventanilla 3")
        #expect(t[0].list == "Personal")
        #expect(t[0].rid == "x-apple-reminder://AAA")
        #expect(!t[0].done)
        #expect(t[1].done)
        #expect(t[2].list == "Trabajo" && t[2].due == nil && t[2].priority == "ninguna")
    }

    @Test("un archivo vacío o con basura no rompe nada")
    func basura() {
        #expect(TaskParser.parse("").isEmpty)
        #expect(TaskParser.parse("hola\n\n- algo\n###").isEmpty)
    }
}

@Suite("Fechas y huecos")
struct FechasTests {
    @Test("el formato de fecha ida y vuelta") func formato() {
        let d = fecha(2026, 11, 16, 8, 5)
        #expect(DueFormat.string(d) == "2026-11-16 08:05")
        #expect(DueFormat.parse("2026-11-16 08:05") == d)
        #expect(DueFormat.parse("mañana") == nil)
    }

    @Test("los huecos libres respetan eventos y el horario de 8 a 21") func huecos() {
        let ahora = fecha(2026, 11, 16, 10, 0)
        func ev(_ a: Date, _ b: Date) -> CalEvent {
            CalEvent(id: UUID().uuidString, title: "E", start: a, end: b, allDay: false, calendar: "c")
        }
        let slots = FreeSlots.compute(events: [ev(fecha(2026, 11, 16, 11), fecha(2026, 11, 16, 12))], day: ahora, now: ahora)
        #expect(slots.count == 2)
        #expect(slots[0].start == ahora && slots[0].minutes == 60)
        #expect(slots[1].start == fecha(2026, 11, 16, 12) && slots[1].end == fecha(2026, 11, 16, 21))
    }

    @Test("un evento de todo el día no ocupa horas") func todoElDia() {
        let ahora = fecha(2026, 11, 16, 9, 0)
        let cumple = CalEvent(id: "1", title: "Cumple", start: fecha(2026, 11, 16, 0), end: fecha(2026, 11, 17, 0), allDay: true, calendar: "c")
        let slots = FreeSlots.compute(events: [cumple], day: ahora, now: ahora)
        #expect(slots.count == 1 && slots[0].minutes == 12 * 60)
    }
}

@Suite("Instrucciones al modelo")
struct PromptsTests {
    let tareas = [
        TaskItem(title: "Taller", due: fecha(2026, 11, 17, 8), high: true, notes: "repasar", done: false,
                 list: "Personal", rid: "r1", priority: "alta"),
        TaskItem(title: "Hecha", due: nil, high: false, notes: nil, done: true, list: "Personal", rid: "r2", priority: "ninguna"),
    ]

    @Test("la charla incluye solo las tareas pendientes") func charla() {
        let s = ChatPrompt.system(useTasks: true, tasks: tareas, events: [], calendarGranted: false, now: fecha(2026, 11, 15))
        #expect(s.contains("1. Taller"))
        #expect(s.contains("[prioridad alta]"))
        #expect(!s.contains("Hecha"))
    }

    @Test("sin «usar mis tareas» no se cuela ninguna") func sinTareas() {
        let s = ChatPrompt.system(useTasks: false, tasks: tareas, events: [], calendarGranted: false)
        #expect(!s.contains("Taller"))
    }

    @Test("el calendario de 8 días le dice al modelo qué fecha es cada día") func calendario() {
        let s = ActionPrompt.build(now: fecha(2026, 11, 15), tasks: [], writable: ["Personal"])
        #expect(s.contains("hoy = 2026-11-15"))
        #expect(s.contains("mañana = 2026-11-16"))
    }

    @Test("una tarea de solo lectura se marca así para el modelo") func soloLectura() {
        let t = [TaskItem(title: "Ajena", due: nil, high: false, notes: nil, done: false, list: "Trabajo", rid: "r", priority: "ninguna")]
        let s = ActionPrompt.build(now: fecha(2026, 11, 15), tasks: t, writable: ["Personal"])
        #expect(s.contains("[SOLO LECTURA]"))
    }

    @Test("reconoce si el modelo clasificó como orden") func router() {
        #expect(RouterPrompt.isOrder(#"{"intent":"orden"}"#))
        #expect(!RouterPrompt.isOrder(#"{"intent":"charla"}"#))
        #expect(!RouterPrompt.isOrder("hola"))
    }
}

@Suite("Mensajes de error")
struct ErrorTextTests {
    @Test("la lista que no existe se explica en claro (el error real de Recordatorios)")
    func listaInexistente() {
        let crudo = #"RuntimeError: 733:766: execution error: Reminders detectó un error: No puede obtenerse list 1 whose name = "Jarvis-pruebas". Índice no válido. (-1719)"#
        let claro = ErrorText.friendly(crudo)
        #expect(claro.contains("«Jarvis-pruebas»"))
        #expect(claro.contains("no existe"))
        #expect(!claro.contains("-1719"))
    }

    @Test("otros errores pasan sin tocarse")
    func otros() {
        #expect(ErrorText.friendly("No hay cambios para deshacer.") == "No hay cambios para deshacer.")
    }
}

@Suite("Arquitectura: la pared del Core")
struct ArquitecturaTests {
    /// JarvisCore es lógica pura: si alguien le mete pantallas, voz, calendario o Recordatorios, esta prueba falla.
    @Test("JarvisCore solo importa Foundation")
    func soloFoundation() throws {
        let raiz = URL(fileURLWithPath: #filePath)      // …/Tests/JarvisCoreTests/este.swift
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/JarvisCore")
        let archivos = FileManager.default.enumerator(at: raiz, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" } ?? []
        #expect(archivos.count > 5, "no encontré los archivos del Core en \(raiz.path)")
        let prohibidos = ["SwiftUI", "AppKit", "EventKit", "AVFoundation", "Speech", "Combine"]
        for url in archivos {
            let texto = try String(contentsOf: url, encoding: .utf8)
            for linea in texto.split(separator: "\n") where linea.hasPrefix("import ") {
                let modulo = linea.dropFirst(7).trimmingCharacters(in: .whitespaces)
                #expect(!prohibidos.contains(modulo), "\(url.lastPathComponent) importa \(modulo)")
            }
        }
    }
}
