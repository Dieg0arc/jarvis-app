import Foundation
import SwiftUI

enum TaskParser {
    static func parse(_ text: String) -> [TaskItem] {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd HH:mm"

        var out: [TaskItem] = []
        var currentList = ""
        for raw in text.split(separator: "\n", omittingEmptySubsequences: true) {
            var line = String(raw)
            if line.hasPrefix("## Lista: ") {
                currentList = String(line.dropFirst(10))
                continue
            }
            let done: Bool
            if line.hasPrefix("- [ ] ") {
                done = false
            } else if line.hasPrefix("- [x] ") {
                done = true
            } else {
                continue
            }
            line = String(line.dropFirst(6))

            // Identificador al final de la línea: [id:x-apple-reminder://...]
            var rid = ""
            if line.hasSuffix("]"), let r = line.range(of: " [id:", options: .backwards) {
                rid = String(line[r.upperBound..<line.index(before: line.endIndex)])
                line = String(line[..<r.lowerBound])
            }

            var notes: String? = nil
            if let r = line.range(of: " - notas: ") {
                let rawNotes = String(line[r.upperBound...])
                let cleaned = rawNotes.components(separatedBy: "⏎")
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
                    .joined(separator: " · ")
                notes = cleaned.isEmpty ? nil : cleaned
                line = String(line[..<r.lowerBound])
            }

            var priority = "ninguna"
            for name in ["alta", "media", "baja"] {
                if let r = line.range(of: " (prioridad: \(name))") {
                    priority = name
                    line.removeSubrange(r)
                }
            }

            var due: Date? = nil
            if let r = line.range(of: " (vence: "),
               let end = line.range(of: ")", range: r.upperBound..<line.endIndex) {
                let s = String(line[r.upperBound..<end.lowerBound])
                due = fmt.date(from: s)
                line.removeSubrange(r.lowerBound..<end.upperBound)
            }

            out.append(TaskItem(
                title: line.trimmingCharacters(in: .whitespaces),
                due: due, high: priority == "alta", notes: notes, done: done,
                list: currentList, rid: rid, priority: priority
            ))
        }
        return out
    }
}
