import SwiftUI
import JarvisCore

/// Tarjeta de confirmación: lo que Jarvis entendió, escrito en español para que lo verifiques.
/// Nada se escribe en Recordatorios hasta que se pulsa "Confirmar".
struct ProposalCard: View {
    let message: ChatMessage
    let onConfirm: (ChatMessage) -> Void
    let onCancel: (ChatMessage) -> Void
    /// En un espacio angosto (la tarjeta de la neurona) no deja el hueco de 40 pt a la derecha.
    var compact = false

    var body: some View {
        if let p = message.proposal {
            HStack {
                VStack(alignment: .leading, spacing: 10) {
                    Text("PROPUESTA DE JARVIS")
                        .jfont(11, .semibold)
                        .tracking(1.6)
                        .foregroundStyle(Theme.cyan)
                    Text(p.headline)
                        .jfont(17, .semibold)
                        .foregroundStyle(Theme.text)
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(Array(p.lines.enumerated()), id: \.offset) { _, line in
                            Text(line)
                                .jfont(14)
                                .foregroundStyle(Theme.text.opacity(0.85))
                        }
                    }
                    footer(p)
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.cyan.opacity(0.08)))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Theme.cyan.opacity(0.35), lineWidth: 1)
                )
                if !compact { Spacer(minLength: 40) }
            }
        }
    }

    @ViewBuilder
    private func footer(_ p: Proposal) -> some View {
        switch p.status {
        case .pending:
            HStack(spacing: 10) {
                Button("Cancelar") { onCancel(message) }
                    .buttonStyle(.bordered)
                Button("Confirmar") { onConfirm(message) }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.cyan.opacity(0.9))
            }
            .padding(.top, 4)
        case .working:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Aplicando…")
                    .jfont(13)
                    .foregroundStyle(Theme.textDim)
            }
        case .done(let text):
            Label(text, systemImage: "checkmark.circle.fill")
                .jfont(13, .medium)
                .foregroundStyle(Theme.green)
        case .failed(let text):
            Label(text, systemImage: "exclamationmark.triangle.fill")
                .jfont(13, .medium)
                .foregroundStyle(Theme.red)
        case .cancelled:
            Text("Cancelado")
                .jfont(13)
                .foregroundStyle(Theme.textDim)
        }
    }
}
