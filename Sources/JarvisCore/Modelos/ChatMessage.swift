import Foundation

// MARK: - Chat y estado de Jarvis

public struct ChatMessage: Identifiable, Hashable {
    public enum Role { case user, assistant }
    public let id = UUID()
    public let role: Role
    public let text: String
    public var proposal: Proposal? = nil   // si no es nil, se muestra como tarjeta de confirmación

    public init(role: Role, text: String, proposal: Proposal? = nil) {
        self.role = role; self.text = text; self.proposal = proposal
    }
}

public struct JarvisError: LocalizedError {
    public let message: String
    public var errorDescription: String? { message }
    public init(message: String) { self.message = message }
}
