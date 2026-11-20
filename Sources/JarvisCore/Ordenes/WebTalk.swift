import Foundation

/// Una página web que pediste abrir. La dirección SIEMPRE es https y se arma aquí (nunca se pasa texto suelto a nadie).
public struct WebRequest: Equatable, Sendable {
    public let url: String
    public let label: String
}

/// «Abre Gmail», «abre youtube en Brave», «necesito que en Brave abras un link que se llame Gmail.com».
/// Es una orden directa: se abre sin preguntar (Diego, 19-nov-2026). Lo único que se abre es un https con un nombre de sitio
/// conocido o un dominio escrito de verdad (nombre.com, .co, .org…). Puro: solo Foundation.
public enum WebTalk {
    /// Nombres de sitios que se dicen sin «.com». Las apps (WhatsApp, Spotify…) NO están aquí: «abre WhatsApp» abre la app.
    static let sites: [String: (url: String, label: String)] = [
        "gmail": ("https://mail.google.com", "Gmail"),
        "correo de google": ("https://mail.google.com", "Gmail"),
        "youtube": ("https://www.youtube.com", "YouTube"),
        "google": ("https://www.google.com", "Google"),
        "google drive": ("https://drive.google.com", "Google Drive"),
        "drive": ("https://drive.google.com", "Google Drive"),
        "google calendar": ("https://calendar.google.com", "Google Calendar"),
        "chatgpt": ("https://chatgpt.com", "ChatGPT"),
        "instagram": ("https://www.instagram.com", "Instagram"),
        "facebook": ("https://www.facebook.com", "Facebook"),
        "linkedin": ("https://www.linkedin.com", "LinkedIn"),
        "netflix": ("https://www.netflix.com", "Netflix"),
        "whatsapp web": ("https://web.whatsapp.com", "WhatsApp Web"),
        "outlook": ("https://outlook.live.com", "Outlook"),
    ]

    private static let openVerb = #"\b(?:abre|abrir|abreme|abrame|abra|abras|abrirme|entra|entrar|ingresa|ingresar|navega|navegar|carga|cargame|muestrame|hable|habla)\b"#
    private static let fillers: Set<String> = [
        "el", "la", "los", "las", "mi", "mis", "un", "una", "de", "del", "en", "a", "al", "por", "favor", "jarvis", "ahora", "ya",
        "pagina", "sitio", "web", "link", "enlace", "que", "se", "llame", "llamado", "llamada", "brave", "browser", "navegador",
        "necesito", "quiero", "puedes", "podrias", "me",
    ]
    private static let domain = #"(?<![@\w.\-/])((?:https?://)?(?:www\.)?[a-z0-9](?:[a-z0-9\-]*[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9\-]*[a-z0-9])?)*\.(?:com|co|org|net|io|dev|edu|gov|ai|tv)(?:\.[a-z]{2})?)(/[A-Za-z0-9._~:/?#@!$&'()*+,;=%\-]*)?(?![\w@])"#

    /// ¿Pide abrir una página? nil si no (entonces «abre X» sigue su camino: app, universidad, proyecto…).
    public static func request(_ text: String) -> WebRequest? {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, !clean.contains("\n"), clean.split(separator: " ").count <= 30 else { return nil }
        let folded = Intent.fold(clean).lowercased()
        let verb = folded.range(of: openVerb, options: .regularExpression) != nil
        let words = MorningRoutine.words(clean)
        // Sin un verbo de abrir no se abre nada: «agrega este link a Fingest: https://…» es enseñar un proyecto, no abrir una página.
        guard verb else { return nil }

        // 1) Un dominio escrito («gmail.com», «https://www.youtube.com/watch?v=…»).
        if let re = try? NSRegularExpression(pattern: domain, options: [.caseInsensitive]),
           let m = re.firstMatch(in: clean, range: NSRange(clean.startIndex..., in: clean)),
           let hostRange = Range(m.range(at: 1), in: clean) {
            var host = String(clean[hostRange]).lowercased()
            for p in ["https://", "http://"] where host.hasPrefix(p) { host.removeFirst(p.count) }
            guard isValidHost(host) else { return nil }
            var path = ""
            if let pr = Range(m.range(at: 2), in: clean) { path = String(clean[pr]) }
            let label = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
            return WebRequest(url: "https://" + host + path, label: label)
        }

        // 2) Un nombre conocido («abre gmail», «abre mi youtube en brave»).
        guard let v = words.firstIndex(where: { ["abre", "abrir", "abreme", "abrame", "abra", "abras", "abrirme", "entra", "entrar", "ingresa", "ingresar", "navega", "navegar", "carga", "cargame", "muestrame"].contains($0) })
        else { return nil }
        let rest = words[(v + 1)...].filter { !fillers.contains($0) }.joined(separator: " ")
        guard let site = sites[rest] else { return nil }
        return WebRequest(url: site.url, label: site.label)
    }

    static func isValidHost(_ h: String) -> Bool {
        guard h.count <= 100, !h.hasPrefix("."), !h.hasSuffix("."), !h.contains("..") else { return false }
        return h.range(of: #"^[a-z0-9.\-]+$"#, options: .regularExpression) != nil
    }

    // MARK: Lo que Jarvis dice

    public static func opened(_ label: String) -> String { "Listo, señor. Abrí \(label) en el navegador." }
    public static func couldNotOpen(_ label: String) -> String { "No pude abrir \(label), señor. Revise que Brave esté instalado." }
}
