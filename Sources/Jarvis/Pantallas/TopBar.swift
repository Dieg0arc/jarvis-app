import SwiftUI
import JarvisCore

// MARK: - Barra superior

struct TopBar: View {
    @ObservedObject var jarvis: JarvisClient

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let now = Clock.now
            HStack(alignment: .center, spacing: 0) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(greetingText(now)), señor")
                        .jfont(26, .semibold)
                        .foregroundStyle(Theme.text)
                    Text(spanishDate(now))
                        .jfont(14)
                        .foregroundStyle(Theme.textDim)
                }
                Spacer(minLength: 20)
                StatusPill(jarvis: jarvis)
                Text(clockText(now))
                    .jfont(48, .thin)
                    .monospacedDigit()
                    .foregroundStyle(Theme.text)
                    .padding(.leading, 22)
            }
        }
        .frame(height: 58)
    }
}

/// Estado de Jarvis en una sola línea.
struct StatusPill: View {
    @ObservedObject var jarvis: JarvisClient

    private var dot: Color {
        if jarvis.online { return Theme.green }
        return jarvis.starting ? Theme.amber : Theme.red
    }

    private var text: String {
        if jarvis.online {
            return jarvis.model.isEmpty ? "Jarvis en línea · 100 % local" : "Jarvis en línea · \(jarvis.model) · 100 % local"
        }
        return jarvis.starting ? "Encendiendo… puede tardar un par de minutos" : "Jarvis apagado"
    }

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(dot)
                .frame(width: 9, height: 9)
                .shadow(color: dot.opacity(0.8), radius: 5)
            Text(text)
                .jfont(13)
                .foregroundStyle(Theme.text.opacity(0.85))
                .lineLimit(1)
            if !jarvis.online {
                Button {
                    jarvis.start()
                } label: {
                    if jarvis.starting {
                        ProgressView().controlSize(.small)
                    } else {
                        Text("Encender").jfont(13, .semibold)
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .tint(Theme.cyan.opacity(0.9))
                .disabled(jarvis.starting)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .background(Capsule().fill(Theme.card))
        .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))
    }
}
