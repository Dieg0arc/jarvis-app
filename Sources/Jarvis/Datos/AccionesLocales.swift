import Foundation
import JarvisCore

/// Buscar una app instalada y correr un comando en este Mac. SOLO se llama después de que Diego dijo que sí
/// (ver `AppModel+Autorizacion`): estas funciones no preguntan nada.
enum AppFinder {
    static var folders: [String] {
        ["/Applications", "/System/Applications", "/System/Applications/Utilities", "/Applications/Utilities",
         FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path]
    }

    private static func fold(_ s: String) -> String {
        Intent.fold(s).lowercased().filter { $0.isLetter || $0.isNumber }
    }

    /// Cómo se llaman en inglés las apps de Apple (el nombre del archivo es inglés aunque hables en español).
    private static let spanishNames: [String: String] = [
        "notas": "notes", "calculadora": "calculator", "calendario": "calendar", "correo": "mail", "mensajes": "messages", "fotos": "photos",
        "mapas": "maps", "musica": "music", "recordatorios": "reminders", "contactos": "contacts", "ajustes": "system settings",
        "configuracion": "system settings", "configuracion del sistema": "system settings", "preferencias": "system settings",
        "vista previa": "preview", "reloj": "clock", "libros": "books", "tiempo": "weather", "bolsa": "stocks", "monitor de actividad": "activity monitor",
        "editor de texto": "textedit", "grabadora": "voice memos", "notas de voz": "voice memos", "camara": "photo booth", "atajos": "shortcuts",
    ]

    /// La app que mejor coincide con lo que dijiste («spotify», «notas», «visual studio code»). Mira el nombre del archivo y el nombre
    /// que se ve en tu idioma. nil si ninguna se parece.
    /// `strict`: para una palabra suelta («WhatsApp»): sin alias en español y solo el nombre exacto (o que empiece así, con 5+ letras).
    static func find(_ query: String, strict: Bool = false) -> (name: String, path: String)? {
        let alias = strict ? nil : spanishNames[Intent.fold(query).lowercased().trimmingCharacters(in: .whitespaces)]
        if let alias, let found = find(alias) { return found }
        let q = fold(query)
        guard q.count >= 2 else { return nil }
        let fm = FileManager.default
        var best: (score: Int, name: String, path: String)?
        for dir in folders {
            for entry in (try? fm.contentsOfDirectory(atPath: dir)) ?? [] where entry.hasSuffix(".app") {
                let path = dir + "/" + entry
                let file = String(entry.dropLast(4))
                let shown = fm.displayName(atPath: path).replacingOccurrences(of: ".app", with: "")
                for name in Set([file, shown]) {
                    let n = fold(name)
                    let score: Int
                    if n == q { score = 100 }
                    else if n.hasPrefix(q) && q.count >= (strict ? 5 : 3) { score = 60 - min(n.count - q.count, 40) }
                    else if !strict && q.count >= 4 && n.contains(q) { score = 30 - min(n.count - q.count, 25) }
                    else { continue }
                    if best == nil || score > best!.score { best = (score, shown.isEmpty ? file : shown, path) }
                }
            }
        }
        return best.map { ($0.name, $0.path) }
    }
}

enum CommandRunner {
    struct Outcome { var status: Int32; var output: String; var timedOut: Bool }

    /// Corre `command` con `zsh -lc` (con tu PATH de siempre: npm, git, docker…) en `folder`. Dos minutos como máximo; la salida se recorta.
    /// Se llama solo con un comando que Diego autorizó viendo el texto exacto.
    nonisolated static func run(_ command: String, folder: String, timeout: TimeInterval = 120) async -> Outcome {
        await Task.detached {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/zsh")
            p.arguments = ["-lc", command]
            p.currentDirectoryURL = URL(fileURLWithPath: folder)
            p.standardInput = FileHandle.nullDevice
            let pipe = Pipe()
            p.standardOutput = pipe
            p.standardError = pipe
            do { try p.run() } catch { return Outcome(status: -1, output: "No pude ejecutarlo: \(error.localizedDescription)", timedOut: false) }
            var timedOut = false
            let killer = DispatchWorkItem {
                if p.isRunning { timedOut = true; p.terminate() }
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: killer)
            var data = Data()
            let handle = pipe.fileHandleForReading
            while true {
                let chunk = handle.availableData
                if chunk.isEmpty { break }
                if data.count < 200_000 { data.append(chunk) }
            }
            p.waitUntilExit()
            killer.cancel()
            return Outcome(status: p.terminationStatus, output: String(decoding: data, as: UTF8.self), timedOut: timedOut)
        }.value
    }
}
