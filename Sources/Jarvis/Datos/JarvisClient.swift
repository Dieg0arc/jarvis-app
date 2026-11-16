import Foundation
import SwiftUI
import JarvisCore

@MainActor
final class JarvisClient: ObservableObject {
    @Published var online = false
    @Published var model = ""
    @Published var thinking = false
    @Published var starting = false
    var modelOverride: String?   // solo para pruebas comparativas de modelos
    private var timer: Timer?

    func startPolling() {
        Task { await checkStatus() }
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.checkStatus() }
        }
    }

    func checkStatus() async {
        var req = URLRequest(url: Config.baseURL.appendingPathComponent("health"))
        req.timeoutInterval = 2
        var ok = false
        if let (_, resp) = try? await URLSession.shared.data(for: req),
           (resp as? HTTPURLResponse)?.statusCode == 200 {
            ok = true
        }
        online = ok
        if ok {
            if model.isEmpty { await loadModel() }
        } else {
            model = ""
        }
    }

    private func authorized(_ url: URL, timeout: TimeInterval) -> URLRequest {
        var req = URLRequest(url: url)
        req.setValue("Bearer \(Config.apiKey())", forHTTPHeaderField: "Authorization")
        req.timeoutInterval = timeout
        return req
    }

    func loadModel() async {
        let req = authorized(Config.baseURL.appendingPathComponent("v1/info"), timeout: 3)
        if let (data, _) = try? await URLSession.shared.data(for: req),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let m = obj["model"] as? String {
            model = m
        }
    }

    /// Enciende Ollama, Docker y Jarvis usando start_jarvis.sh (sin abrir el navegador).
    func start() {
        guard !starting else { return }
        starting = true
        Task.detached {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/bash")
            p.arguments = [Config.startScript.path, "--no-open"]
            p.standardOutput = FileHandle.nullDevice
            p.standardError = FileHandle.nullDevice
            do {
                try p.run()
                p.waitUntilExit()
            } catch {
                // Si ni siquiera pudo arrancar, esperar a que termine hundiría la app.
            }
            await MainActor.run { self.starting = false }
            await self.checkStatus()
        }
    }

    /// Al abrir la app: si Jarvis no responde, lo enciende solo.
    func autoStartIfNeeded() async {
        await checkStatus()
        if !online && !starting { start() }
    }

    /// Habla DIRECTO con Ollama, sin el agente del servidor (que a veces entra en un bucle de
    /// herramientas y termina con "Maximum turns reached"). `json` fuerza una salida JSON válida.
    func ollamaChat(system: String?, messages: [[String: String]], json: Bool) async throws -> String {
        var req = URLRequest(url: URL(string: "http://127.0.0.1:11434/api/chat")!)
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

    /// Charla con el modelo. Va directo a Ollama; si falla (y no es modo orden), usa el servidor.
    func chat(_ prompt: String, history: [ChatMessage], system: String? = nil, json: Bool = false) async throws -> String {
        thinking = true
        defer { thinking = false }
        var messages: [[String: String]] = []
        for m in history.suffix(10) {
            messages.append(["role": m.role == .user ? "user" : "assistant", "content": m.text])
        }
        do {
            return try await ollamaChat(system: system, messages: messages, json: json)
        } catch {
            if json { throw error }   // en modo orden no hay plan B: mejor un error claro
            return try await chatViaServer(prompt, history: history, system: system)
        }
    }

    /// Plan B para la charla libre: pasa por el servidor de OpenJarvis.
    func chatViaServer(_ prompt: String, history: [ChatMessage], system: String? = nil) async throws -> String {
        thinking = true
        defer { thinking = false }

        var req = authorized(Config.baseURL.appendingPathComponent("v1/chat/completions"), timeout: 180)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")

        var messages: [[String: String]] = []
        if let system { messages.append(["role": "system", "content": system]) }
        for m in history.suffix(10) {
            messages.append(["role": m.role == .user ? "user" : "assistant", "content": m.text])
        }
        let body: [String: Any] = [
            "model": modelOverride ?? (model.isEmpty ? Config.defaultModel : model),
            "messages": messages,
            "max_tokens": 800,
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else {
            throw JarvisError(message: "Jarvis respondió con un error.")
        }
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = obj["choices"] as? [[String: Any]],
              let msg = choices.first?["message"] as? [String: Any],
              let text = msg["content"] as? String else {
            throw JarvisError(message: "No entendí la respuesta de Jarvis.")
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Pregunta sobre tus datos (Deep Research): lee la base de conocimiento.
    func research(_ query: String) async throws -> String {
        thinking = true
        defer { thinking = false }

        var req = authorized(Config.baseURL.appendingPathComponent("api/research"), timeout: 180)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = ["query": query, "model": model.isEmpty ? Config.defaultModel : model]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, resp) = try await URLSession.shared.bytes(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else {
            throw JarvisError(message: "Jarvis respondió con un error.")
        }
        var text = ""
        for try await line in bytes.lines {
            guard line.hasPrefix("data: ") else { continue }
            let json = String(line.dropFirst(6))
            if let d = json.data(using: .utf8),
               let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
               (o["type"] as? String) == "synthesis",
               let t = o["text"] as? String {
                text += t
            }
        }
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.isEmpty ? "No encontré una respuesta en tus datos." : clean
    }
}
