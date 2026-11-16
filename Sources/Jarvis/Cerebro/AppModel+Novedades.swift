import Foundation
import JarvisCore

extension AppModel {
    /// Trae las novedades de IA o de gym, las escribe en el chat (con la fuente) y, por voz, las dice.
    /// Solo LEE páginas públicas; no escribe nada en tus tareas.
    func deliverNews(_ kind: NewsKind, byVoice: Bool) async {
        let picks = await NewsService.fetch(kind)
        chat.append(ChatMessage(role: .assistant, text: News.chatText(kind, picks)))
        guard byVoice else { return }
        voice.replyByVoice = false      // ya se dice aquí; no se repite lo que aparece en el chat
        voice.say([.text(News.spoken(kind, picks))])
    }
}
