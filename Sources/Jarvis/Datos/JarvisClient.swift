import Foundation
import SwiftUI
import JarvisCore

/// Habla con Ollama, el único motor de lenguaje. Desde el WP0.4 Jarvis ya NO depende del servidor de OpenJarvis ni de Docker:
/// «en línea» significa que Ollama responde.
@MainActor
final class JarvisClient: ObservableObject {
    @Published var online = false
    @Published var model = ""
    @Published var thinking = false
    @Published var starting = false
    var modelOverride: String?   // solo para pruebas comparativas de modelos
    private var timer: Timer?

    static let ollamaURL = URL(string: "http://127.0.0.1:11434")!

    func startPolling() {
        Task { await checkStatus() }
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.checkStatus() }
        }
    }

    /// En línea = Ollama contesta. El modelo es el configurado (`Config.defaultModel`); si no está instalado, el primer
    /// mensaje lo dice con un error claro (ver `ollamaChat`).
    func checkStatus() async {
        var req = URLRequest(url: Self.ollamaURL.appendingPathComponent("api/version"))
        req.timeoutInterval = 2
        var ok = false
        if let (_, resp) = try? await URLSession.shared.data(for: req),
           (resp as? HTTPURLResponse)?.statusCode == 200 {
            ok = true
        }
        online = ok
        model = ok ? Config.defaultModel : ""
    }

    /// Enciende solo Ollama (la app) y espera hasta ~60 s a que responda. No toca Docker.
    func start() {
        guard !starting else { return }
        starting = true
        Task {
            if !ProjectLauncher.simulated {
                await Task.detached {
                    let p = Process()
                    p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
                    p.arguments = ["-a", "Ollama"]
                    p.standardOutput = FileHandle.nullDevice
                    p.standardError = FileHandle.nullDevice
                    try? p.run()
                    p.waitUntilExit()
                }.value
            }
            for _ in 0..<30 {
                await checkStatus()
                if online { break }
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
            starting = false
        }
    }

    /// Al abrir la app: si Ollama no responde, lo enciende solo.
    func autoStartIfNeeded() async {
        await checkStatus()
        if !online && !starting { start() }
    }

    /// Habla DIRECTO con Ollama. `json` fuerza una salida JSON válida.
    func ollamaChat(system: String?, messages: [[String: String]], json: Bool) async throws -> String {
        var req = URLRequest(url: Self.ollamaURL.appendingPathComponent("api/chat"))
        req.httpMethod = "POST"
        req.timeoutInterval = 180
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var msgs = messages
        if let system { msgs.insert(["role": "system", "content": system], at: 0) }
        var body: [String: Any] = [
            "model": modelOverride ?? (model.isEmpty ? Config.defaultModel : model),
            "messages": msgs,
            "stream": false,
            "think": false,
            // La charla se queda corta (se dice en voz alta); las órdenes en JSON necesitan más espacio.
            "options": ["temperature": json ? 0.0 : 0.4, "num_predict": json ? 400 : 220],
            // Mantiene el modelo despierto: evita la espera de volver a cargarlo.
            "keep_alive": "30m",
        ]
        if json { body["format"] = "json" }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let started = Date()
        let (data, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode
        guard status == 200 else {
            if status == 404 {
                let name = (body["model"] as? String) ?? "el modelo"
                throw JarvisError(message: "El modelo «\(name)» no está instalado en Ollama. Instálalo con: ollama pull \(name)")
            }
            throw JarvisError(message: "El modelo respondió con un error.")
        }
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let msg = obj["message"] as? [String: Any],
              let text = msg["content"] as? String else {
            throw JarvisError(message: "No entendí la respuesta del modelo.")
        }
        // Solo tiempos y tamaños, nunca el contenido de lo que hablas.
        let load = ((obj["load_duration"] as? Double) ?? 0) / 1e9
        Perf.log("modelo", started, "carga=\(String(format: "%.1f", load))s entrada=\(obj["prompt_eval_count"] ?? 0) salida=\(obj["eval_count"] ?? 0) json=\(json)")
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Charla con el modelo (siempre directo a Ollama; ya no hay servidor de respaldo). `prompt` se conserva por compatibilidad
    /// con quienes llaman: lo que importa es `history`, que ya incluye la última frase.
    func chat(_ prompt: String, history: [ChatMessage], system: String? = nil, json: Bool = false) async throws -> String {
        thinking = true
        defer { thinking = false }
        var messages: [[String: String]] = []
        for m in history.suffix(10) {
            messages.append(["role": m.role == .user ? "user" : "assistant", "content": m.text])
        }
        return try await ollamaChat(system: system, messages: messages, json: json)
    }
}
