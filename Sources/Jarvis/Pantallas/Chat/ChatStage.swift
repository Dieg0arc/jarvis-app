import SwiftUI
import JarvisCore

/// Charla (rediseño del 19-nov): sin la tarjeta lateral. La neurona flota arriba, centrada y sin marco, con su estado debajo;
/// la conversación ocupa todo el ancho que necesita y se lee cómoda. Tocar la neurona enciende o apaga el micrófono.
struct ChatStage: View {
    @ObservedObject var model: AppModel
    @Environment(\.uiScale) private var uiScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    private var voice: VoiceService { model.voice }

    var body: some View {
        VStack(spacing: 10) {
            neuron
            ChatPanel(jarvis: model.jarvis, voice: model.voice, chat: $model.chat, input: $model.input,
                      useData: $model.useData, send: model.send,
                      onConfirm: model.confirm, onCancel: model.cancel,
                      onBriefing: { Task { await model.runBriefing(waitForTasks: false) } },
                      orbState: model.orbState, onToggleVoice: model.toggleVoice)
                .frame(maxWidth: 960)
        }
        .frame(maxWidth: .infinity)
        .onAppear {
            guard !appeared else { return }
            withAnimation(.spring(response: 0.9, dampingFraction: 0.82).delay(0.1)) { appeared = true }
        }
    }

    private var neuron: some View {
        VStack(spacing: 6) {
            NeuronView(state: model.orbState, meter: voice.meter)
                .frame(width: 250 * uiScale, height: 190 * uiScale)
                .scaleEffect(appeared || reduceMotion ? 1 : 0.85)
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
            HStack(spacing: 8) {
                if voice.active {
                    Image(systemName: "mic.fill").jfont(11).symbolEffect(.pulse, isActive: voice.hearing)
                }
                Text(model.orbCaption).jfont(12, .medium).tracking(3)
            }
            .foregroundStyle(model.jarvis.online ? Color.white : Theme.red.opacity(0.9))
            if !model.orbHint.isEmpty {
                Text(model.orbHint)
                    .jfont(12)
                    .foregroundStyle(voice.ignoredLine != nil && !voice.hearing ? Theme.amber : Color.white.opacity(0.6))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 520)
            }
        }
        .animation(.smooth(duration: 0.35), value: model.orbCaption)
    }
}
