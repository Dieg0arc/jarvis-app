import Foundation
import JarvisCore

/// Las direcciones que la rutina de la mañana puede abrir. Viven en `routine.json` (en openjarvis-local, fuera de git),
/// no en el código. Solo se abre lo que esté en la lista cerrada `RoutineLink`, y solo si la dirección tiene un
/// formato válido: nada de lo que se diga en voz alta decide qué se abre.
///
/// routine.json:  { "spotify": "spotify:playlist:XXXX",
///                  "github": "https://…", "moodle": "https://…", "q10": "https://…", "browser": "Brave Browser" }
struct RoutineConfig {
    var spotify: String?
    var github: String?
    var moodle: String?
    var q10: String?
    var browser: String?

    static var file: URL { Config.projectDir.appendingPathComponent("routine.json") }

    static func load() -> RoutineConfig {
        guard let data = try? Data(contentsOf: file),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: String] else { return RoutineConfig() }
        return RoutineConfig(spotify: obj["spotify"], 
                             github: obj["github"], moodle: obj["moodle"], q10: obj["q10"], browser: obj["browser"])
    }

    // MARK: Validación

    static func isValidSpotifyURI(_ s: String) -> Bool {
        s.range(of: #"^spotify:(playlist|album|track):[A-Za-z0-9]{10,40}$"#, options: .regularExpression) != nil
    }

    static func isValidWebURL(_ s: String) -> Bool {
        guard let u = URL(string: s), u.scheme == "https", let host = u.host, !host.isEmpty else { return false }
        return true
    }

    static func isValidAppName(_ s: String) -> Bool {
        s.range(of: #"^[A-Za-z0-9 ._-]{1,40}$"#, options: .regularExpression) != nil
    }

    // MARK: Abrir

    /// Solo para pruebas (JARVIS_SIN_ABRIR=1): no abre nada de verdad, solo anota qué habría abierto.
    nonisolated(unsafe) static var abiertoEnPruebas: [String] = []

    /// Abre un destino de la lista cerrada. Devuelve falso si no está configurado o no es válido.
    @discardableResult
    func open(_ link: RoutineLink) -> Bool {
        if ProcessInfo.processInfo.environment["JARVIS_SIN_ABRIR"] != nil {
            Self.abiertoEnPruebas.append(link.rawValue)
            return true
        }
        switch link {
        case .playlist:
            guard let uri = spotify, Self.isValidSpotifyURI(uri) else { return false }
            // El URI ya está validado (solo letras y números), así que cabe en el guion sin comillas raras.
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            p.arguments = ["-e", "tell application \"Spotify\" to play track \"\(uri)\""]
            p.standardOutput = FileHandle.nullDevice
            p.standardError = FileHandle.nullDevice
            return (try? p.run()) != nil
        case .github: return openWeb(github)
        case .moodle: return openWeb(moodle)
        case .q10: return openWeb(q10)
        }
    }

    /// Abre los enlaces de un proyecto (solo https, máximo 12) en el navegador de routine.json. Devuelve cuántos abrió.
    func openLinks(_ urls: [String]) -> Int {
        let valid = Array(urls.filter { Self.isValidWebURL($0) }.prefix(ProjectBook.maxLinks))
        if ProcessInfo.processInfo.environment["JARVIS_SIN_ABRIR"] != nil {
            Self.abiertoEnPruebas.append(contentsOf: valid)
            return valid.count
        }
        return valid.filter { openWeb($0) }.count
    }

    /// Abre la dirección de TU computador (localhost o 127.0.0.1, p. ej. el servidor de un proyecto) en el navegador de routine.json.
    func openLocal(_ url: String) -> Bool {
        guard ProjectBook.isValidLocal(url) else { return false }
        if ProcessInfo.processInfo.environment["JARVIS_SIN_ABRIR"] != nil {
            Self.abiertoEnPruebas.append("local:\(url)")
            return true
        }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        if let b = browser, Self.isValidAppName(b) { p.arguments = ["-a", b, url] } else { p.arguments = [url] }
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        return (try? p.run()) != nil
    }

    private func openWeb(_ url: String?) -> Bool {
        guard let url, Self.isValidWebURL(url) else { return false }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        if let b = browser, Self.isValidAppName(b) { p.arguments = ["-a", b, url] } else { p.arguments = [url] }
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        return (try? p.run()) != nil
    }
}
