import AppKit
import AVFoundation
import Foundation
import Speech
import JarvisCore

/// Voz de Jarvis. Tocas el cerebro y se queda escuchando; solo atiende lo que empieza con «Jarvis».
/// Lo que TÚ dices se convierte en texto dentro del Mac (dictado del sistema en modo local, nunca el de internet). Lo que Jarvis
/// RESPONDE suena por defecto con la voz de Álvaro (edge-tts), y eso envía ese texto a Microsoft; con `voice/voz.txt` = `local`
/// (o sin internet) suena con voz local y nada sale del Mac.
/// Si el dictado local en español no está instalado, no se usa el de Apple en internet: se avisa.
@MainActor
final class VoiceService: NSObject, ObservableObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    /// Modo conversación encendido (el cerebro fue tocado).
    @Published var active = false
    /// Estás hablando ahora mismo (se oye voz).
    @Published var hearing = false
    /// Dijiste «Jarvis» solo: la próxima frase ya es la orden.
    @Published var awake = false
    @Published var speaking = false
    /// Lo que va entendiendo mientras hablas.
    @Published var transcript = ""
    /// Última frase que no fue para Jarvis (se muestra un momento y se olvida).
    @Published var ignoredLine: String?
    @Published var notice: String?
    @Published var voiceReplies: Bool = UserDefaults.standard.object(forKey: "voiceReplies") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(voiceReplies, forKey: "voiceReplies")
            if !voiceReplies { stopSpeaking() }
        }
    }

    /// Se llama con la orden (sin la palabra «Jarvis») cuando terminas de hablar.
    var onFinal: ((String) -> Void)?
    /// Solo para pruebas: cuenta lo que pasó ("orden: …", "ignorado: …", "despierto").
    var onEvent: ((String) -> Void)?
    /// La última orden fue por voz: entonces Jarvis también contesta hablando.
    var replyByVoice = false

    let engine = AVAudioEngine()
    let shared = AudioShared()
    var task: SFSpeechRecognitionTask?
    var segmentID = 0
    var segmentStart = Date()
    var committed = ""      // frases que el dictado ya cerró dentro de esta orden
    var current = ""        // frase que se está escuchando
    var lastChange = Date()
    var awakeUntil = Date.distantPast
    var watcher: Task<Void, Never>?
    var noticeTask: Task<Void, Never>?
    var ignoredTask: Task<Void, Never>?
    var resumeTask: Task<Void, Never>?
    var muted = false
    let debug = ProcessInfo.processInfo.environment["JARVIS_VOICE_DEBUG"] != nil
    let synth = AVSpeechSynthesizer()
    var player: AVAudioPlayer?
    var speakToken = 0
    var piperProcess: Process?
    var xttsProcess: Process?
    var playCont: CheckedContinuation<Void, Never>?
    /// Volumen real de la voz que suena ahora (lo lee el orbe).
    let meter = VoiceMeter()
    /// Qué voz habló cada cosa («ultron:id», «xtts», «piper»). Sirve para las pruebas y para depurar.
    var engineLog: [String] = []
    /// Si Álvaro (en línea) falló, se deja de intentar un rato para no esperar en cada frase.
    var alvaroDownUntil = Date.distantPast
    var meterTask: Task<Void, Never>?
    /// La voz de Jarvis (timbre de la película, en español) ya cargó y puede hablar.
    @Published var xttsReady = false
    lazy var recognizer: SFSpeechRecognizer? = Self.makeRecognizer()

    override init() {
        super.init()
        synth.delegate = self
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.engineChanged() }
        }
    }
}
