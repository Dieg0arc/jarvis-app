import SwiftUI
import JarvisCore

// MARK: - Chat

struct ChatPanel: View {
    @ObservedObject var jarvis: JarvisClient
    @ObservedObject var voice: VoiceService
    @Binding var chat: [ChatMessage]
    @Binding var input: String
    @Binding var useData: Bool
    let send: () -> Void
    let onConfirm: (ChatMessage) -> Void
    let onCancel: (ChatMessage) -> Void
    let onBriefing: () -> Void
    var orbState: OrbState = .idle
    var onToggleVoice: () -> Void = {}

    private func chip(_ text: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(text, systemImage: icon)
                .jfont(12, .medium)
                .foregroundStyle(Theme.cyan)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Capsule().fill(Theme.cyan.opacity(0.12)))
                .overlay(Capsule().stroke(Theme.cyan.opacity(0.25), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(jarvis.thinking)
    }

    private var placeholder: String {
        if !jarvis.online { return "Jarvis está apagado" }
        return "Pregunta o pide algo…"
    }

    /// Baja hasta el final con un pequeño retraso, para que el mensaje ya esté medido.
    /// Se repite una segunda vez: un globo largo termina de medirse un instante después y, si no, queda a medias.
    private func scrollDown(_ proxy: ScrollViewProxy) {
        for delay in [0.08, 0.35] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                withAnimation(.easeOut(duration: 0.2)) {
                    proxy.scrollTo("bottom", anchor: .bottom)
                }
            }
        }
    }

    var body: some View {
        GlassCard {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    // La neurona ya está fija a la izquierda: aquí solo un icono, como en Tareas y Agenda.
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.cyan.opacity(0.16))
                        Image(systemName: "bubble.left.and.bubble.right").jfont(15, .semibold).foregroundStyle(Theme.cyan)
                    }
                    .frame(width: 34, height: 34)
                    .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Charla")
                            .jfont(17, .semibold)
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                        Text(voice.active ? (voice.hearing ? "Te escucho…" : "Escuchando · di «Jarvis»") : "Toca la neurona para hablar")
                            .jfont(12)
                            .foregroundStyle(voice.active ? Theme.cyan : Theme.textDim)
                            .lineLimit(1)
                    }
                    .fixedSize()
                    Spacer(minLength: 8)
                    Button(action: onBriefing) {
                        ViewThatFits(in: .horizontal) {
                            Label("Resumen del día", systemImage: "sun.max").fixedSize()
                            Image(systemName: "sun.max")
                        }
                        .jfont(12, .medium)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.cyan)
                    .help("Resumen del día: agenda, tareas y plan")
                    Button {
                        if voice.speaking { voice.stopSpeaking() } else { voice.voiceReplies.toggle() }
                    } label: {
                        Image(systemName: voice.speaking ? "stop.fill"
                              : (voice.voiceReplies ? "speaker.wave.2.fill" : "speaker.slash.fill"))
                            .jfont(13)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(voice.voiceReplies ? Theme.cyan : Theme.textDim)
                    .help(voice.speaking ? "Callar a Jarvis"
                          : (voice.voiceReplies ? "Jarvis contesta en voz alta cuando le hablas (clic para silenciar)"
                             : "Voz silenciada (clic para activar)"))
                    Toggle(isOn: $useData) {
                        ViewThatFits(in: .horizontal) {
                            Text("Usar mis tareas").fixedSize()
                            Text("Mis tareas").fixedSize()
                            Image(systemName: "checklist")
                        }
                        .jfont(12)
                        .foregroundStyle(Theme.textDim)
                    }
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .tint(Theme.cyan)
                }
                .padding(.horizontal, 22)
                .padding(.top, 16)
                .padding(.bottom, 8)

                ScrollViewReader { proxy in
                    ScrollView {
                        // VStack (no Lazy): con Lazy las alturas de los globos aún no pintados son un cálculo aproximado y el scroll no llegaba al final.
                        VStack(spacing: 10) {
                            ForEach(chat) { m in
                                Group {
                                    if m.proposal != nil {
                                        ProposalCard(message: m, onConfirm: onConfirm, onCancel: onCancel)
                                    } else {
                                        Bubble(message: m)
                                    }
                                }
                                .id(m.id)
                            }
                            if jarvis.thinking {
                                HStack {
                                    Text("Pensando…")
                                        .jfont(14)
                                        .foregroundStyle(Theme.cyan)
                                        .padding(12)
                                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.05)))
                                    Spacer()
                                }
                                .id("thinking")
                            }
                            Color.clear.frame(height: 1).id("bottom")
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 14)
                        .padding(.bottom, 14)
                    }
                    .defaultScrollAnchor(.bottom)
                    // Borde suave arriba y abajo: el texto se desvanece en vez de cortarse en seco contra el encabezado y los chips.
                    .mask(
                        VStack(spacing: 0) {
                            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 14)
                            Rectangle().fill(.black)
                            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 14)
                        }
                    )
                    .onChange(of: chat.last?.id) { scrollDown(proxy) }
                    .onChange(of: chat.count) { scrollDown(proxy) }
                    .onChange(of: jarvis.thinking) { scrollDown(proxy) }
                }

                if let notice = voice.notice {
                    Text(notice)
                        .jfont(12)
                        .foregroundStyle(Theme.amber)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 22)
                        .padding(.bottom, 2)
                }

                if input.isEmpty && jarvis.online {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            chip("¿Qué tengo hoy?", "sun.max") { input = "¿Qué tengo hoy?"; send() }
                            chip("¿Por dónde empiezo?", "arrow.right.circle") { input = "¿Por dónde empiezo?"; send() }
                            chip("Nueva tarea", "plus.circle") { input = "Agrégame una tarea que se llame " }
                        }
                        .padding(.horizontal, 18)
                    }
                    .padding(.top, 4)
                }

                HStack(spacing: 10) {
                    TextField(placeholder, text: $input)
                        .textFieldStyle(.plain)
                        .jfont(16)
                        .foregroundStyle(Theme.text)
                        .padding(14)
                        .frame(minWidth: 60, maxWidth: .infinity)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.06)))
                        .disabled(!jarvis.online)
                        .onSubmit(send)
                    Button(action: send) {
                        Image(systemName: "arrow.up.circle.fill")
                            .jfont(32)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.cyan)
                    .disabled(!jarvis.online || jarvis.thinking || input.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
            }
        }
    }
}
