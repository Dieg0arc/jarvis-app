import Foundation
import JarvisCore

/// Trae los titulares de las páginas públicas de `News.feeds` (lista cerrada, solo https). Solo LEE: pide la página y listo.
/// No envía nada tuyo (ni tareas, ni agenda, ni tu nombre): la petición lleva un nombre de cliente genérico.
/// Guarda en memoria lo último que trajo 30 minutos, para no pedir las páginas cada vez.
@MainActor
enum NewsService {
    private static var cache: [NewsKind: (at: Date, picks: [Headline])] = [:]

    static func fetch(_ kind: NewsKind, now: Date = Date()) async -> [Headline] {
        // Prueba sin internet: JARVIS_SIN_INTERNET=1 (la misma que usa la voz).
        if ProcessInfo.processInfo.environment["JARVIS_SIN_INTERNET"] != nil { return [] }
        if let c = cache[kind], now.timeIntervalSince(c.at) < 1_800, !c.picks.isEmpty { return c.picks }

        let feeds = News.feeds(kind)
        let results = await withTaskGroup(of: (Int, [Headline]).self) { group -> [(Int, [Headline])] in
            for (i, feed) in feeds.enumerated() {
                group.addTask { (i, await Self.download(feed)) }
            }
            var out: [(Int, [Headline])] = []
            for await r in group { out.append(r) }
            return out
        }
        let ordered = results.sorted { $0.0 < $1.0 }.map { (feed: feeds[$0.0], headlines: $0.1) }
        let picks = News.pick(ordered, now: now)
        if !picks.isEmpty { cache[kind] = (now, picks) }
        return picks
    }

    private nonisolated static func download(_ feed: News.Feed) async -> [Headline] {
        guard let url = URL(string: feed.url), url.scheme == "https" else { return [] }
        var req = URLRequest(url: url, timeoutInterval: 8)
        req.setValue("Jarvis", forHTTPHeaderField: "User-Agent")
        req.setValue("application/rss+xml, application/xml, text/xml", forHTTPHeaderField: "Accept")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200, data.count < 3_000_000 else { return [] }
        return News.parse(data, source: feed.source)
    }
}
