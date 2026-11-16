import Foundation

/// A qué lista va una tarea nueva. Lo decide el código, no el modelo ni el orden alfabético.
public enum ListChoice {
    /// Las listas de prueba existen para las autopruebas, no para el día a día.
    public static func isTestList(_ name: String) -> Bool {
        Intent.fold(name).hasPrefix("jarvis-prueba")
    }

    /// Si el usuario (o el modelo) nombró una lista permitida, esa. Si no, la primera lista REAL
    /// (no de prueba) por orden alfabético; y solo si no hay ninguna real, una de prueba.
    public static func choose(requested: String?, writable: Set<String>) -> String? {
        if let r = requested?.trimmingCharacters(in: .whitespaces), !r.isEmpty,
           let match = writable.first(where: { Intent.fold($0) == Intent.fold(r) }) {
            return match
        }
        let real = writable.filter { !isTestList($0) }.sorted()
        return real.first ?? writable.sorted().first
    }
}
