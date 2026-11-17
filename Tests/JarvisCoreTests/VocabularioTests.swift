import Testing
@testable import JarvisCore

@Suite("Vocabulario del dictado")
struct VocabularioTests {
    @Test("«Jarvis» va primero y entran proyectos, alias, materias y apps sin repetir")
    func contenido() {
        let v = DictationVocabulary.contextual(projects: ["Fingest"], aliases: ["fin gest", "Fingest"], subjects: ["Electiva II", "Inglés"])
        #expect(v.first == "Jarvis")
        for esperado in ["Fingest", "fin gest", "Electiva II", "Inglés", "Warp", "Brave", "Spotify", "Moodle"] {
            #expect(v.contains(esperado), "falta \(esperado)")
        }
        #expect(v.filter { $0.lowercased() == "fingest" }.count == 1, "sin repetidos aunque cambien las mayúsculas")
    }

    @Test("descarta vacíos, textos larguísimos y se queda en 100 frases")
    func limites() {
        let muchos = (0..<300).map { "Proyecto\($0)" }
        let v = DictationVocabulary.contextual(projects: muchos + ["", "   ", String(repeating: "x", count: 200)])
        #expect(v.count == DictationVocabulary.maxPhrases)
        #expect(v.first == "Jarvis")
        #expect(!v.contains(""))
        #expect(!v.contains { $0.count > DictationVocabulary.maxLength })
        #expect(DictationVocabulary.contextual() == ["Jarvis"] + DictationVocabulary.apps)
    }
}
