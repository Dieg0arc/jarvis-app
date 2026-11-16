import Foundation
import Testing
@testable import JarvisCore

private let rss = """
<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0" xmlns:dc="http://purl.org/dc/elements/1.1/"><channel><title>Xataka</title>
<item><title><![CDATA[Nvidia planea un salto radical para no depender de Samsung]]></title>
<link>https://www.xataka.com/robotica-e-ia/nvidia-samsung</link><pubDate>Sun, 15 Nov 2026 11:01:22 +0000</pubDate></item>
<item><title><![CDATA[Una IA de otro tipo  que solo dará respuestas como un 0,82]]></title>
<link>https://www.xataka.com/componentes/ia-rentable</link><pubDate>Sun, 15 Nov 2026 10:01:25 +0000</pubDate></item>
<item><title>Noticia vieja de hace un mes</title><link>https://www.xataka.com/x/vieja</link><pubDate>Thu, 15 Oct 2026 10:00:00 +0000</pubDate></item>
<item><title>Sin fecha</title><link>https://www.xataka.com/x/sinfecha</link></item>
</channel></rss>
"""

private let atom = """
<?xml version="1.0"?><feed xmlns="http://www.w3.org/2005/Atom"><title>Blog</title>
<entry><title>Entrada Atom</title><link href="https://ejemplo.com/a"/><updated>2026-11-15T20:00:00Z</updated></entry></feed>
"""

@Suite("Novedades de IA y de gym")
struct NovedadesTests {
    let ahora = fecha(2026, 11, 16, 9, 0)

    @Test("lee RSS con CDATA, fechas y enlaces; ignora lo que no entiende")
    func leeRSS() {
        let h = News.parse(Data(rss.utf8), source: "Xataka")
        #expect(h.count == 4)
        #expect(h[0].title == "Nvidia planea un salto radical para no depender de Samsung")
        #expect(h[0].link == "https://www.xataka.com/robotica-e-ia/nvidia-samsung" && h[0].source == "Xataka" && h[0].date != nil)
        #expect(h[3].date == nil)
    }

    @Test("lee Atom")
    func leeAtom() {
        let h = News.parse(Data(atom.utf8), source: "Blog")
        #expect(h.count == 1 && h[0].title == "Entrada Atom" && h[0].link == "https://ejemplo.com/a" && h[0].date != nil)
    }

    @Test("basura no rompe nada")
    func basura() {
        #expect(News.parse(Data("esto no es xml <<<".utf8), source: "x").isEmpty)
        #expect(News.parse(Data(), source: "x").isEmpty)
    }

    @Test("elige los más recientes, sin viejos ni sin fecha ni repetidos")
    func elige() {
        let feed = News.feeds(.ai)[0]
        let h = News.parse(Data(rss.utf8), source: "Xataka")
        let picks = News.pick([(feed, h + h)], now: ahora)             // repetidos a propósito
        #expect(picks.map(\.title) == ["Nvidia planea un salto radical para no depender de Samsung", "Una IA de otro tipo  que solo dará respuestas como un 0,82"])
    }

    @Test("prefiere la sección pedida (entrenamiento) aunque sea más vieja")
    func prefiere() {
        let f = News.Feed(url: "https://x.test/f", source: "Vitónica", prefer: "entrenamiento")
        let a = Headline(title: "Receta de lentejas", link: "https://x.test/recetas/lentejas", date: fecha(2026, 11, 16, 8), source: "V")
        let b = Headline(title: "Rutina de espalda", link: "https://x.test/entrenamiento/espalda", date: fecha(2026, 11, 14, 8), source: "V")
        #expect(News.pick([(f, [a, b])], now: ahora, max: 1).first?.title == "Rutina de espalda")
    }

    @Test("lo que se dice: sin URL, con ordinales, y recorta los larguísimos")
    func dice() {
        let h = News.parse(Data(rss.utf8), source: "Xataka")
        let s = News.spoken(.ai, News.pick([(News.feeds(.ai)[0], h)], now: ahora))
        #expect(s.hasPrefix("Estas son las novedades de IA, señor. Primero: Nvidia") && s.contains("Segundo: Una IA de otro tipo que solo"))
        #expect(!s.contains("http"))
        let largo = String(repeating: "palabra ", count: 40)
        #expect(News.clean(largo).count <= 152 && News.clean(largo).hasSuffix("…"))
        #expect(News.spoken(.gym, []) == "No pude traer las novedades del gym, señor. Quizá no hay internet o la página no respondió.")
    }

    @Test("el chat lleva la fuente de cada titular")
    func chat() {
        let h = News.parse(Data(rss.utf8), source: "Xataka")
        let t = News.chatText(.ai, News.pick([(News.feeds(.ai)[0], h)], now: ahora))
        #expect(t.hasPrefix("Novedades de IA, señor:\n• Nvidia") && t.contains("(Xataka)"))
    }

    @Test("solo páginas https de una lista cerrada")
    func listaCerrada() {
        for k in NewsKind.allCases {
            #expect(!News.feeds(k).isEmpty)
            for f in News.feeds(k) { #expect(f.url.hasPrefix("https://"), "\(f.url)") }
        }
    }

    @Test("entiende «IA» o «gym», y no adivina si dices las dos o ninguna")
    func entiende() {
        for q in ["IA", "las de ia", "de inteligencia artificial", "inteligencia artificial por favor", "AI"] { #expect(News.choice(q) == .ai, "«\(q)»") }
        for q in ["gym", "el gym", "del gimnasio", "de ejercicio", "fitness", "deporte"] { #expect(News.choice(q) == .gym, "«\(q)»") }
        for q in ["ia y gym", "las dos", "sí", "mmm", ""] { #expect(News.choice(q) == nil, "«\(q)»") }
    }

    @Test("las novedades se ofrecen al FINAL: solo si dices «no» o no contestas a «¿con qué comenzamos?»")
    func rutina() {
        func enNovedades() -> MorningRoutine {
            var r = MorningRoutine(); _ = r.beginDay(greeting: Phrases.greetings[0])
            _ = r.hear("no")                                   // sin playlist
            #expect(r.step == .askStart)                       // lo primero es tu día y «¿con qué comenzamos?»
            _ = r.hear("no")                                   // no quiero empezar con nada
            return r
        }
        var a = enNovedades()
        #expect(a.step == .askNews)
        #expect(a.hear("de IA") == [.news(.ai), .finish] && !a.isActive)
        var b = enNovedades()
        #expect(b.hear("el gym") == [.news(.gym), .finish])
        var c = enNovedades()
        #expect(c.hear("no, gracias") == [.say([.phrase(Phrases.stayHere)]), .finish])
        var d = enNovedades()
        #expect(d.hear("eh") == [.say([.text(News.retry)]), .expectAnswer])
        #expect(d.hear("eh") == [.finish])
    }

    @Test("si dices que sí a «¿con qué comenzamos?», te ayuda y NO te ofrece novedades")
    func siNoOfrece() {
        var r = MorningRoutine(); _ = r.beginDay(greeting: Phrases.greetings[0]); _ = r.hear("no")
        let ctx = RoutineContext(suggestion: .init(title: "Informe", reason: "es lo más urgente", rid: "rid-1"))
        let a = r.hear("sí, empecemos", context: ctx)
        #expect(a.first == .focus(rid: "rid-1") && a.last == .finish && !r.isActive)
        #expect(!a.contains(.say([.text(News.question)])))
    }

    @Test("«novedades de IA» en el chat o por voz las trae, y no crea ninguna tarea")
    func router() {
        for q in ["novedades de IA", "dame las noticias de inteligencia artificial", "qué hay de nuevo en IA", "algo nuevo del gym", "noticias del gimnasio"] {
            guard case .news(let k) = Router.decide(q) else { Issue.record("«\(q)» debía traer novedades, salió \(Router.decide(q))"); continue }
            #expect(k == (q.contains("IA") || q.contains("inteligencia") ? .ai : .gym), "«\(q)»")
        }
        for q in ["novedades", "cuéntame algo", "tengo una novedad con mi tarea"] {
            switch Router.decide(q) { case .news, .newsAsk: Issue.record("«\(q)» no debía traer novedades"); default: break }
        }
    }

    @Test("«dime una noticia de ella del día» (IA mal dictada) trae las de IA; sin tema, pregunta")
    func ella() {
        for q in ["Dime una noticia de ella del día", "dame noticias de i a", "noticias de eia"] {
            guard case .news(.ai) = Router.decide(q) else { Issue.record("«\(q)» debía traer las de IA, salió \(Router.decide(q))"); continue }
        }
        for q in ["dime una noticia del día", "dame las novedades", "hay noticias", "cuéntame las noticias de hoy", "quiero una noticia"] {
            #expect(Router.decide(q) == .newsAsk, "«\(q)» debía preguntar de qué")
        }
        #expect(News.choice("i a") == .ai && News.choice("ella") == .ai)
    }
}
