import Foundation

/// ¿Esta página ya está abierta en el navegador? Se compara el SITIO (el host, sin «www.»), no la dirección entera:
/// si ya tienes Moodle en cualquier pestaña, no se abre otra aunque estés en un curso distinto.
public enum TabMatch {
    /// El host en minúsculas y sin «www.» (nil si no es una dirección web).
    public static func host(_ url: String) -> String? {
        guard let h = URL(string: url.trimmingCharacters(in: .whitespacesAndNewlines))?.host?.lowercased(), !h.isEmpty else { return nil }
        return h.hasPrefix("www.") ? String(h.dropFirst(4)) : h
    }

    /// Sí, si alguna pestaña (`tabs`, una dirección por elemento) es del mismo sitio que `url`.
    public static func isAlreadyOpen(_ url: String, tabs: [String]) -> Bool {
        guard let target = host(url) else { return false }
        return tabs.contains { host($0) == target }
    }

    /// Lo que devuelve el navegador: una dirección por línea. Se descartan líneas vacías.
    public static func parseTabList(_ output: String) -> [String] {
        output.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
}
