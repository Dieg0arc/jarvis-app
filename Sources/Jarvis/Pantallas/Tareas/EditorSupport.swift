import SwiftUI
import JarvisCore

let priorityOptions = ["ninguna", "baja", "media", "alta"]

func priorityLabel(_ p: String) -> String {
    switch p {
    case "alta": return "Alta"
    case "media": return "Media"
    case "baja": return "Baja"
    default: return "Ninguna"
    }
}

struct FieldBox: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
    }
}

extension View {
    func fieldBox() -> some View { modifier(FieldBox()) }
}

struct FieldLabel: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased())
            .jfont(11, .semibold)
            .tracking(1.4)
            .foregroundStyle(Theme.textDim)
    }
}

struct SheetBackground: View {
    var body: some View {
        LinearGradient(colors: [Theme.bgTop, Theme.bgBottom], startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
    }
}
