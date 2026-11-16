import SwiftUI
import JarvisCore

// MARK: - Inicio (lo esencial: el cerebro, lo último que dijo Jarvis y tres accesos)

struct HomeView: View {
    @ObservedObject var model: AppModel
    @Binding var module: Module

    private var jarvis: JarvisClient { model.jarvis }
    private var voice: VoiceService { model.voice }

    private var orbBlock: some View {
        VStack(spacing: 6) {
            OrbView(state: model.orbState, meter: voice.meter)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .frame(minHeight: 150)
                .contentShape(Rectangle())
                .onTapGesture { model.toggleVoice() }
                .onHover { inside in
                    if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() }
                }
                .help(voice.active ? "Apagar el micrófono" : "Tocar para hablarle a Jarvis")
                .accessibilityLabel("Cerebro de Jarvis")
                .accessibilityHint(voice.active ? "Apaga el micrófono" : "Enciende el micrófono para hablarle")
                .accessibilityAddTraits(.isButton)
            HStack(spacing: 8) {
                if voice.active {
                    Image(systemName: "mic.fill")
                        .jfont(11)
                        .symbolEffect(.pulse, isActive: voice.hearing)
                }
                Text(model.orbCaption)
                    .jfont(12, .semibold)
                    .tracking(3)
            }
            .foregroundStyle(jarvis.online ? Theme.cyan.opacity(0.85) : Theme.red.opacity(0.85))
            Text(model.orbHint)
                .jfont(12)
                .foregroundStyle(voice.ignoredLine != nil && !voice.hearing ? Theme.amber : Theme.textDim)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 520, minHeight: 32, alignment: .top)
        }
    }

    /// Lo último que dijo Jarvis, corto. La conversación completa está en «Charla».
    @ViewBuilder
    private var homeReply: some View {
        if let last = model.chat.last, last.role == .assistant {
            if last.proposal != nil {
                ProposalCard(message: last, onConfirm: model.confirm, onCancel: model.cancel)
            } else {
                HStack(alignment: .top, spacing: 12) {
                    Text(markdown(last.text.components(separatedBy: "\n\n").first ?? last.text))
                        .jfont(15)
                        .foregroundStyle(Theme.text)
                        .lineLimit(3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if last.text.count > 170 || last.text.contains("\n\n") {
                        Button("Ver todo") { withAnimation { module = .chat } }
                            .buttonStyle(.plain)
                            .jfont(13, .medium)
                            .foregroundStyle(Theme.cyan)
                    }
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.06)))
            }
        } else if jarvis.thinking {
            Text("Pensando…")
                .jfont(14)
                .foregroundStyle(Theme.cyan)
                .padding(12)
        }
    }

    private var homeInput: some View {
        HStack(spacing: 10) {
            TextField(jarvis.online ? "Pregunta o pide algo…" : "Jarvis está apagado", text: $model.input)
                .textFieldStyle(.plain)
                .jfont(16)
                .foregroundStyle(Theme.text)
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.07)))
                .disabled(!jarvis.online)
                .onSubmit(model.send)
            Button(action: model.send) {
                Image(systemName: "arrow.up.circle.fill").jfont(32)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.cyan)
            .disabled(!jarvis.online || jarvis.thinking || model.input.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    private var homeCards: some View {
        TimelineView(.periodic(from: .now, by: 60)) { _ in
            let t = HomeSummary.tasks(model.tasks.tasks)
            let a = HomeSummary.agenda(model.calendar)
            let talk = model.chat.filter { $0.role == .user }.count
            HStack(spacing: 14) {
                ModuleCard(module: .tasks, tint: t.tint, headline: t.headline, detail: t.detail) { withAnimation { module = .tasks } }
                ModuleCard(module: .agenda, tint: Theme.violet, headline: a.headline, detail: a.detail) { withAnimation { module = .agenda } }
                ModuleCard(module: .chat, tint: Theme.green, headline: "Charla con Jarvis",
                           detail: talk == 0 ? "Aún no hay mensajes" : (talk == 1 ? "1 mensaje tuyo" : "\(talk) mensajes tuyos")) { withAnimation { module = .chat } }
            }
        }
    }

    var body: some View {
        VStack(spacing: 14) {
            TopBar(jarvis: jarvis)
            orbBlock
            VStack(spacing: 10) {
                homeReply
                homeInput
            }
            .frame(maxWidth: 680)
            homeCards
                .frame(maxWidth: 1000)
        }
    }
}
