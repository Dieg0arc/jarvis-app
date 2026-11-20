import SwiftUI
import JarvisCore

/// La tarjeta de la neurona: va FIJA a la izquierda en todas las pantallas (Inicio, Tareas, Agenda, Charla, Gastos).
/// Arriba, el nombre y el estado; en medio, la neurona 3D (tocarla enciende o apaga el micrófono); abajo, lo que Jarvis
/// dice o propone (por ejemplo una tarjeta «Anotar un gasto» para confirmar) y donde le escribes.
/// En «Charla» (`compact`) la conversación ya está a la vista, así que solo queda la neurona y su estado.
struct NeuronCard: View {
    @ObservedObject var model: AppModel
    @Binding var module: Module
    var compact = false
    @Environment(\.uiScale) private var uiScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    private var jarvis: JarvisClient { model.jarvis }
    private var voice: VoiceService { model.voice }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("JARVIS").jfont(11, .semibold).tracking(3).foregroundStyle(Color.white.opacity(0.7))
                Spacer()
                HStack(spacing: 6) {
                    Circle().fill(jarvis.online ? Color.white : Theme.red).frame(width: 6, height: 6)
                    Text(jarvis.online ? "En línea" : "Apagado").jfont(12).foregroundStyle(Color.white.opacity(0.7))
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)

            NeuronView(state: model.orbState, meter: voice.meter)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .frame(minHeight: 190)
                .scaleEffect(appeared || reduceMotion ? 1 : 0.88)
                .opacity(appeared || reduceMotion ? 1 : 0)
                .contentShape(Rectangle())
                .onTapGesture { model.toggleVoice() }
                .onHover { inside in
                    if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() }
                }
                .help(voice.active ? "Apagar el micrófono" : "Tocar para hablarle a Jarvis")
                .accessibilityElement()
                .accessibilityLabel("Neurona de Jarvis, \(model.orbCaption.lowercased())")
                .accessibilityHint(voice.active ? "Apaga el micrófono" : "Enciende el micrófono para hablarle")
                .accessibilityAddTraits(.isButton)

            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    if voice.active {
                        Image(systemName: "mic.fill").jfont(11).symbolEffect(.pulse, isActive: voice.hearing)
                    }
                    Text(model.orbCaption).jfont(12, .medium).tracking(3)
                }
                .foregroundStyle(jarvis.online ? Color.white : Theme.red.opacity(0.9))
                .contentTransition(.opacity)
                if compact { hint } else { reply }
            }
            .padding(.horizontal, 16)
            .frame(minHeight: compact ? 70 : 112, alignment: .top)
            .animation(.smooth(duration: 0.35), value: model.orbCaption)

            if !compact {
                input
                    .padding(16)
            } else {
                Color.clear.frame(height: 16)
            }
        }
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color(hex: 0x0B0E13)))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(Color.white.opacity(0.07), lineWidth: 1))
        .animation(.smooth(duration: 0.4), value: compact)
        .onAppear {
            guard !appeared else { return }
            withAnimation(.spring(response: 0.9, dampingFraction: 0.82).delay(0.1)) { appeared = true }
        }
    }

    private var hint: some View {
        Text(model.orbHint.isEmpty ? "Toca la neurona para hablarle." : model.orbHint)
            .jfont(13)
            .foregroundStyle(voice.ignoredLine != nil && !voice.hearing ? Theme.amber : Color.white.opacity(0.6))
            .multilineTextAlignment(.center)
            .lineLimit(3)
    }

    /// Lo último que dijo Jarvis, una propuesta para confirmar, o cómo empezar. La conversación completa está en «Charla».
    @ViewBuilder
    private var reply: some View {
        if let last = model.chat.last, last.role == .assistant {
            if last.proposal != nil {
                ProposalCard(message: last, onConfirm: model.confirm, onCancel: model.cancel, compact: true)
                    .transition(.rise)
            } else {
                VStack(spacing: 6) {
                    Text(markdown(last.text.components(separatedBy: "\n\n").first ?? last.text))
                        .jfont(13)
                        .foregroundStyle(Color.white.opacity(0.88))
                        .lineLimit(4)
                        .multilineTextAlignment(.center)
                    if last.text.count > 170 || last.text.contains("\n\n") {
                        Button("Ver todo") { withAnimation(.smooth(duration: 0.4)) { module = .chat } }
                            .buttonStyle(.plain)
                            .jfont(12, .medium)
                            .foregroundStyle(Color.white.opacity(0.7))
                    }
                }
                .transition(.rise)
            }
        } else if jarvis.thinking {
            Text("Pensando…").jfont(13).foregroundStyle(Color.white.opacity(0.7))
        } else {
            hint
        }
    }

    private var input: some View {
        let empty = model.input.trimmingCharacters(in: .whitespaces).isEmpty
        return HStack(spacing: 8) {
            TextField(jarvis.online ? "Pregunta o pide algo…" : "Jarvis está apagado", text: $model.input)
                .textFieldStyle(.plain)
                .jfont(14)
                .foregroundStyle(Color.white)
                .disabled(!jarvis.online)
                .onSubmit(model.send)
            Button(action: model.send) {
                Image(systemName: "arrow.up")
                    .jfont(13, .bold)
                    .foregroundStyle(Theme.onInk)
                    .frame(width: 32 * uiScale, height: 32 * uiScale)
                    .background(Circle().fill(Color.white))
            }
            .buttonStyle(.plain)
            .disabled(!jarvis.online || jarvis.thinking || empty)
            .opacity(empty ? 0.35 : 1)
            .scaleEffect(empty ? 0.92 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: empty)
            .accessibilityLabel("Enviar")
        }
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .frame(height: 46 * uiScale)
        .background(Capsule().fill(Color.white.opacity(0.08)))
    }
}
