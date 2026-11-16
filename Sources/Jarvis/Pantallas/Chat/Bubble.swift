import SwiftUI
import JarvisCore

struct Bubble: View {
    let message: ChatMessage

    var body: some View {
        let isUser = message.role == .user
        HStack {
            if isUser { Spacer(minLength: 70) }
            Text(markdown(message.text))
                .jfont(15)
                .foregroundStyle(Theme.text)
                .textSelection(.enabled)
                .padding(13)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(isUser ? Theme.cyan.opacity(0.18) : Color.white.opacity(0.06))
                )
            if !isUser { Spacer(minLength: 70) }
        }
    }
}
