import Foundation

/// El volumen de la voz de Jarvis en este instante (0 = silencio, 1 = fuerte).
/// Es una variable simple y NO está publicada: el orbe la lee en cada cuadro de su animación,
/// así la pantalla no se redibuja 25 veces por segundo mientras Jarvis habla.
final class VoiceMeter: @unchecked Sendable {
    var level: Double = 0
}
