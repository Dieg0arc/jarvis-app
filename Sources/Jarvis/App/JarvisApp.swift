import SwiftUI
import JarvisCore

@main
struct JarvisApp: App {
    init() {
        // Escribirle a un proceso que ya murió (por ejemplo el escritor de Recordatorios) no debe cerrar la app.
        signal(SIGPIPE, SIG_IGN)
        // Solo para pruebas: JARVIS_SELFTEST=1 ejecuta la autoprueba de escritura y sale.
        // JARVIS_SELFTEST=chat prueba la comprensión de órdenes (sin escribir nada).
        let mode = ProcessInfo.processInfo.environment["JARVIS_SELFTEST"]
        if mode == "1" || mode == "chat" || mode == "briefing" || mode == "calendar" || mode == "voice" || mode == "listen" || mode == "frases" || mode == "ui" || mode == "voz" || mode == "dia" || mode == "sonda" || mode == "conversacion" || mode == "agente" || mode == "enlaces" || mode == "proyectos" || mode == "gastos" || mode == "capturas" {
            setvbuf(stdout, nil, _IONBF, 0)   // que la salida de las pruebas se vea al instante
            Task { @MainActor in
                switch mode {
                case "chat": await ChatTest.run()
                case "briefing": await ChatTest.briefing()
                case "calendar": await ChatTest.calendarCheck()
                case "voice": await ChatTest.voiceCheck()
                case "listen": await ChatTest.listenLive()
                case "frases": await FrasesTest.run()
                case "ui": await UITest.run()
                case "voz": await VozTest.run()
                case "dia": await FrasesTest.dia()
                case "sonda": await SondaTest.run()
                case "conversacion": await SondaTest.conversacion()
                case "agente": await AgenteTest.run()
                case "enlaces": await SondaTest.enlaces()
                case "proyectos": await ProyectosTest.run()
                case "gastos": await SondaTest.gastos()
                case "capturas": await CapturasTest.run()
                default: await SelfTest.run()
                }
                fflush(stdout)
                exit(0)
            }
        }
    }

    var body: some Scene {
        WindowGroup("Jarvis") {
            ContentView()
                .frame(minWidth: 1040, minHeight: 700)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1280, height: 860)
    }
}
