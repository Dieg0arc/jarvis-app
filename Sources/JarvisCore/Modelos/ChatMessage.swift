import Foundation

// MARK: - Chat y estado de Jarvis

public struct ChatMessage: Identifiable, Hashable {
    public enum Role { case user, assistant }
    public let id = UUID()
    public let role: Role
    public var text: String                // var: el avance de Claude en vivo se actualiza en el mismo mensaje
    public var proposal: Proposal? = nil   // si no es nil, se muestra como tarjeta de confirmación
    /// Un mensaje que solo se escribe (nunca se lee en voz alta): el avance de Claude en vivo.
    public var silent = false

    public init(role: Role, text: String, proposal: Proposal? = nil, silent: Bool = false) {
        self.role = role; self.text = text; self.proposal = proposal; self.silent = silent
    }
}

public struct JarvisError: LocalizedError {
    public let message: String
    public var errorDescription: String? { message }
    public init(message: String) { self.message = message }
}
