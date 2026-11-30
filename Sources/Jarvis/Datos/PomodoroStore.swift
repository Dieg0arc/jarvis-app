import AppKit
import Foundation
import JarvisCore

/// El pomodoro: qué tareas marcaste como «de pomodoro», el que está en marcha (reloj de cada segundo, ventanita flotante y
/// avisos del Mac para el final de cada bloque) y sus controles (pausa, saltar, detener). Lo único que guarda en disco son las
/// marcas (ids de tareas, en UserDefaults); no escribe nada en Recordatorios.
@MainActor
final class PomodoroStore: ObservableObject {
    @Published private(set) var session: PomodoroSession?
    /// Se actualiza cada segundo mientras hay un pomodoro: es lo que hace avanzar el reloj en pantalla.
    @Published private(set) var now = Date()
    /// Cuándo se pausó (nil = corriendo). Mientras está en pausa el reloj se queda quieto y no gasta tiempo.
    @Published private(set) var pausedAt: Date?
    /// Minimizado: solo el número, pausa y siguiente. Un clic lo agranda. Vale para la ventanita y para la tarjeta dentro de la app.
    @Published var isCompact = false { didSet { window.setCompact(isCompact) } }
    /// ¿Jarvis está al frente? Entonces el pomodoro se ve DENTRO de la app y la ventanita flotante se esconde.
    @Published private(set) var appActive = NSApplication.shared.isActive
    /// Las tareas que marcaste como pomodoro.
    @Published private(set) var marked: Set<String>
    /// Si Jarvis acaba de preguntar por chat «¿cuánto tiempo tiene?»: la tarea de la que hablaba (vacío = sin tarea).
    var pendingTask: String?
    /// Se llama cuando se cumple TODO el tiempo (no al detenerlo): con el id de la tarea (si había) y su título.
    var onCompleted: ((String?, String) -> Void)?

    private var taskID: String?
    private static let noticePrefix = "jarvis.pomodoro."
    private static let markKey = "pomodoroMarked"
    private var noticeIDs: [String] = []
    private var timer: Timer?
    private let window = PomodoroWindow()

    init() {
        marked = Set(UserDefaults.standard.stringArray(forKey: Self.markKey) ?? [])
        for (name, active) in [(NSApplication.didBecomeActiveNotification, true), (NSApplication.didResignActiveNotification, false)] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.appActive = active
                    self?.refreshWindow()
                }
            }
        }
    }

    /// La ventanita flotante solo se ve con un pomodoro en marcha y Jarvis atrás; con Jarvis al frente se ve en la app.
    private func refreshWindow() {
        if session != nil, !appActive { window.show(self) } else { window.tuck() }
    }

    var isPaused: Bool { pausedAt != nil }
    /// La hora que enseña el reloj: congelada mientras está en pausa.
    var clockNow: Date { pausedAt ?? now }
    var remainingText: String { session.map { PomodoroSession.clock($0.remaining(now: clockNow)) } ?? "" }

    // MARK: Marcas

    func isMarked(_ t: TaskItem) -> Bool { marked.contains(t.id) }

    /// ¿Hay un pomodoro en marcha de esta tarea?
    func isRunning(for t: TaskItem) -> Bool { session != nil && taskID == t.id }

    func toggleMark(_ t: TaskItem) {
        if marked.contains(t.id) { marked.remove(t.id) } else { marked.insert(t.id) }
        UserDefaults.standard.set(Array(marked), forKey: Self.markKey)
    }

    // MARK: Pomodoro

    /// Empieza ya: reparte `minutes` en bloques, abre la ventanita y programa un aviso por cada fin de bloque.
    /// `taskID` = la tarea de Recordatorios a la que pertenece: al cumplir todo el tiempo se marca como hecha.
    func start(task: String, taskID: String? = nil, minutes: Int) {
        stop()
        let s = PomodoroSession.begin(task: task, totalMinutes: minutes, now: Date())
        self.taskID = taskID
        session = s
        now = Date()
        scheduleNotices(s)
        refreshWindow()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    func stop() {
        cancelNotices()
        session = nil
        pausedAt = nil
        pendingTask = nil
        taskID = nil
        timer?.invalidate(); timer = nil
        window.hide()
    }

    func togglePause() { isPaused ? resume() : pause() }

    func pause() {
        guard session != nil, pausedAt == nil else { return }
        pausedAt = Date()
        cancelNotices()                       // en pausa no hay nada que avisar
    }

    func resume() {
        guard let paused = pausedAt, let s = session else { return }
        let moved = s.shifted(by: Date().timeIntervalSince(paused))    // la pausa no gasta tiempo
        pausedAt = nil
        session = moved
        now = Date()
        scheduleNotices(moved)
    }

    /// Salta al bloque que sigue (de enfoque a descanso, o de descanso a enfoque). Si era el último, termina.
    func skip() {
        guard let s = session else { return }
        guard let next = s.skipping(now: Date()) else { stop(); return }
        cancelNotices()
        pausedAt = nil
        session = next
        now = Date()
        scheduleNotices(next)
    }

    private func tick() {
        guard pausedAt == nil else { return }
        now = Date()
        guard var s = session else { return }
        while s.isOver(now: now) {                 // si el Mac durmió, se pone al día de un golpe
            guard let next = s.next() else {       // se cumplió todo el tiempo: el aviso final ya está programado
                let id = taskID
                session = nil
                taskID = nil
                noticeIDs = []
                timer?.invalidate(); timer = nil
                window.hide()
                onCompleted?(id, s.task)           // la tarea se marca como hecha
                return
            }
            s = next
        }
        if s != session { session = s }
    }

    private func cancelNotices() {
        noticeIDs.forEach { Notifier.shared.cancel(id: $0) }
        noticeIDs = []
    }

    /// Un aviso del Mac por cada fin de bloque, programados de una vez (salen aunque Jarvis esté detrás de otra ventana).
    private func scheduleNotices(_ first: PomodoroSession) {
        var cursor: PomodoroSession? = first
        var i = 0
        while let s = cursor {
            let id = Self.noticePrefix + String(i)
            let notice = s.endNotice
            Notifier.shared.schedule(id: id, title: notice.title, body: notice.body, at: s.end)
            noticeIDs.append(id)
            cursor = s.next()
            i += 1
        }
    }
}
