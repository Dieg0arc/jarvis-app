import Foundation

/// Mensajes de error que se entienden. Los errores crudos de Recordatorios (AppleScript) no le dicen nada a nadie.
public enum ErrorText {
    /// Ejemplo real: «No puede obtenerse list 1 whose name = "Jarvis-pruebas". Índice no válido. (-1719)»
    public static func friendly(_ error: String) -> String {
        if let re = try? NSRegularExpression(pattern: #"whose name = "([^"]+)""#),
           let m = re.firstMatch(in: error, range: NSRange(error.startIndex..., in: error)),
           let r = Range(m.range(at: 1), in: error) {
            return "La lista «\(error[r])» no existe en Recordatorios. Créala con ese nombre, o quítala de las listas permitidas."
        }
        return error
    }
}
