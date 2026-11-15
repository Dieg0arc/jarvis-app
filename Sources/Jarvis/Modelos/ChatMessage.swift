import Foundation
import SwiftUI

// MARK: - Chat y estado de Jarvis

struct ChatMessage: Identifiable, Hashable {
    enum Role { case user, assistant }
    let id = UUID()
    let role: Role
    let text: String
    var proposal: Proposal? = nil   // si no es nil, se muestra como tarjeta de confirmación
}

struct JarvisError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}
