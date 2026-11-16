import AppKit
import AVFoundation
import Foundation
import Speech
import JarvisCore

extension VoiceService {
    // MARK: Palabra «Jarvis»
    // La lógica vive en el Core (`Wake`), donde tiene pruebas automáticas. Aquí solo quedan los nombres de siempre.

    static func isJarvis(_ token: String) -> Bool { Wake.isJarvis(token) }

    /// ¿Le hablas a Jarvis (al inicio o al final de la frase)? Devuelve lo que pides, sin la palabra «Jarvis».
    static func parseWake(_ raw: String) -> (called: Bool, command: String) { Wake.parse(raw) }
}
