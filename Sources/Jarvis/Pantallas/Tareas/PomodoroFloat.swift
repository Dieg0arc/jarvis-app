import SwiftUI
import AppKit
import JarvisCore

/// El pomodoro tiene dos formas de verse, y las dos pueden ir minimizadas (solo el número, pausa y siguiente):
///  · la ventanita flotante (siempre encima de todo, también sobre Brave y otras apps) cuando Jarvis NO está al frente;
///  · una tarjeta dentro de la app (`PomodoroOverlay`) cuando Jarvis está al frente, y entonces la ventanita se esconde.
enum PomodoroSize {
    static let expanded = NSSize(width: 304, height: 441)
    static let compact = NSSize(width: 236, height: 60)
}

@MainActor
final class PomodoroWindow {
    private var panel: NSPanel?

    /// Solo para pruebas: el tamaño y si está a la vista (nil si no hay ventana).
    var debugState: (size: NSSize, visible: Bool)? { panel.map { ($0.frame.size, $0.isVisible) } }

    /// `force` solo lo usa la autoprueba (con JARVIS_SIN_ABRIR no se abre ninguna ventana de verdad).
    func show(_ store: PomodoroStore, force: Bool = false) {
        guard force || ProcessInfo.processInfo.environment["JARVIS_SIN_ABRIR"] == nil else { return }
        if panel == nil {
            let size = store.isCompact ? PomodoroSize.compact : PomodoroSize.expanded
            // (No tocar `sizingOptions` del NSHostingView: vacío deja `fittingSize` en 0×0 y la ventana no se ve.)
            let host = NSHostingView(rootView: PomodoroFloatView(pomodoro: store))
            host.frame = NSRect(origin: .zero, size: size)
            host.autoresizingMask = [.width, .height]
            // Cristal esmerilado de verdad: desenfoca lo que haya detrás de la ventanita (Brave, el escritorio…).
            let glass = NSVisualEffectView(frame: NSRect(origin: .zero, size: size))
            glass.material = .hudWindow
            glass.blendingMode = .behindWindow
            glass.state = .active
            glass.wantsLayer = true
            glass.layer?.cornerRadius = store.isCompact ? 30 : 28
            glass.layer?.cornerCurve = .continuous
            glass.layer?.masksToBounds = true
            glass.addSubview(host)
            let p = NSPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
            p.contentView = glass
            p.level = .floating
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.isMovableByWindowBackground = true
            p.hidesOnDeactivate = false
            p.isReleasedWhenClosed = false
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            if let screen = NSScreen.main?.visibleFrame {
                p.setFrameOrigin(NSPoint(x: screen.maxX - size.width - 8, y: screen.maxY - size.height - 8))
            }
            panel = p
        }
        panel?.orderFrontRegardless()
    }

    /// Cambia entre grande y píldora sin mover la esquina de arriba a la derecha.
    func setCompact(_ compact: Bool) {
        guard let p = panel else { return }
        let size = compact ? PomodoroSize.compact : PomodoroSize.expanded
        let old = p.frame
        p.setFrame(NSRect(x: old.maxX - size.width, y: old.maxY - size.height, width: size.width, height: size.height), display: true, animate: true)
        (p.contentView as? NSVisualEffectView)?.layer?.cornerRadius = compact ? 30 : 28
        p.invalidateShadow()
    }

    /// La esconde pero la deja creada (así vuelve en el mismo sitio donde la dejaste).
    func tuck() { panel?.orderOut(nil) }

    func hide() {
        panel?.close()
        panel = nil
    }
}

/// Un botón redondo del pomodoro.
struct RoundButton: View {
    let icon: String
    let size: CGFloat
    let filled: Bool
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size * 0.38, weight: .bold))
                .frame(width: size, height: size)
                .background(Circle().fill(filled ? Theme.ink : Color.white.opacity(0.08)))
                .foregroundStyle(filled ? Theme.onInk : Theme.text)
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

/// El pomodoro (referencia: Focus To-Do). Grande: anillo con el tiempo, puntitos y pausa / detener / saltar.
/// Minimizado: solo el número, pausa y siguiente; un clic lo agranda. `inApp` = dentro de la app (lleva su propio cristal);
/// en la ventanita el desenfoque lo pone la ventana.
struct PomodoroFloatView: View {
    @ObservedObject var pomodoro: PomodoroStore
    var inApp = false
    /// Siempre en píldora (la mini de dentro de la app), sin importar si la ventanita está minimizada o no.
    var forceCompact = false
    /// Qué pasa al darle clic a la píldora. Sin esto, la agranda.
    var onOpen: (() -> Void)? = nil

    private func endText(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_CO")
        f.dateFormat = "h:mm a"
        return f.string(from: d).lowercased()
    }

    var body: some View {
        if let s = pomodoro.session {
            let compact = forceCompact || pomodoro.isCompact
            let radius: CGFloat = compact ? 30 : 28
            Group {
                if compact { compactBody(s) } else { expandedBody(s) }
            }
            .frame(width: compact ? PomodoroSize.compact.width : PomodoroSize.expanded.width,
                   height: compact ? PomodoroSize.compact.height : PomodoroSize.expanded.height)
            .modifier(CardSurface(inApp: inApp, radius: radius))
            .animation(.easeInOut(duration: 0.25), value: compact)
            .animation(.easeInOut(duration: 0.3), value: s.phase)
        }
    }

    // MARK: Minimizado

    private func compactBody(_ s: PomodoroSession) -> some View {
        let focus = s.phase == .focus
        let tint = focus ? Theme.focus : Theme.rest
        let paused = pomodoro.isPaused
        let left = s.remaining(now: pomodoro.clockNow)
        return HStack(spacing: 10) {
            Circle().fill(tint).frame(width: 8, height: 8).opacity(paused ? 0.4 : 1)
            Text(PomodoroSession.clock(left))
                .font(.system(size: 26, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(paused ? Theme.textDim : Theme.text)
                .contentTransition(.numericText())
            Spacer(minLength: 0)
            RoundButton(icon: paused ? "play.fill" : "pause.fill", size: 34, filled: true, help: paused ? "Reanudar" : "Pausar") { pomodoro.togglePause() }
            RoundButton(icon: "forward.end.fill", size: 34, filled: false,
                        help: focus ? "Saltar al descanso" : "Saltar al siguiente pomodoro") { pomodoro.skip() }
        }
        .padding(.horizontal, 16)
        .contentShape(Rectangle())
        .onTapGesture { if let onOpen { onOpen() } else { pomodoro.isCompact = false } }
        .help(onOpen == nil ? "Clic para agrandar" : "Clic para abrir el pomodoro")
    }

    // MARK: Grande

    private func expandedBody(_ s: PomodoroSession) -> some View {
        let focus = s.phase == .focus
        let tint = focus ? Theme.focus : Theme.rest
        let at = pomodoro.clockNow
        let left = s.remaining(now: at)
        let paused = pomodoro.isPaused
        return VStack(spacing: 20) {
            HStack(spacing: 6) {
                Text(s.task.isEmpty ? "Pomodoro" : s.task)
                    .jfont(15, .semibold)
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                Spacer(minLength: 8)
                headerButton("arrow.down.right.and.arrow.up.left", help: "Minimizar") { pomodoro.isCompact = true }
                headerButton("xmark", help: "Cerrar y detener el pomodoro") { pomodoro.stop() }
            }

            ZStack {
                Circle().stroke(Color.white.opacity(0.07), lineWidth: 10)
                Circle()
                    .trim(from: 0, to: max(0.004, s.progress(now: at)))
                    .stroke(tint, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .opacity(paused ? 0.45 : 1)
                VStack(spacing: 4) {
                    Text(PomodoroSession.clock(left))
                        .font(.system(size: 52, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Theme.text)
                        .contentTransition(.numericText())
                        .opacity(!paused && left <= 10 && Int(left) % 2 == 0 ? 0.55 : 1)   // en los últimos 10 s parpadea
                    Text(paused ? "En pausa" : s.phase.name)
                        .jfont(13, .medium)
                        .foregroundStyle(paused ? Theme.textDim : tint)
                }
            }
            .frame(width: 206, height: 206)

            // Puntitos: un pomodoro cada uno (lleno = terminado, aro = el de ahora).
            HStack(spacing: 8) {
                ForEach(0..<s.focusTotal, id: \.self) { i in
                    Circle()
                        .fill(i < s.focusFinished ? tint : Color.white.opacity(0.1))
                        .overlay(Circle().stroke(tint, lineWidth: i == s.focusFinished && focus ? 2 : 0))
                        .frame(width: 10, height: 10)
                }
            }

            HStack(spacing: 20) {
                RoundButton(icon: "stop.fill", size: 44, filled: false, help: "Detener el pomodoro") { pomodoro.stop() }
                RoundButton(icon: paused ? "play.fill" : "pause.fill", size: 62, filled: true,
                            help: paused ? "Reanudar" : "Pausar") { pomodoro.togglePause() }
                RoundButton(icon: "forward.end.fill", size: 44, filled: false,
                            help: focus ? "Saltar al descanso" : "Saltar al siguiente pomodoro") { pomodoro.skip() }
            }

            Text("Todo termina a las \(endText(s.planEnd))")
                .jfont(12)
                .foregroundStyle(Theme.textDim)
        }
        .padding(22)
    }

    private func headerButton(_ icon: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 11, weight: .bold)).frame(width: 24, height: 24)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.textDim)
        .help(help)
    }
}

/// El fondo del pomodoro: dentro de la app lleva el cristal de la app; en la ventanita el desenfoque lo pone la ventana
/// y aquí solo va un velo suave con el borde de luz.
private struct CardSurface: ViewModifier {
    let inApp: Bool
    let radius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if inApp {
            content.background(shape.fill(Color.black.opacity(0.30))).glass(radius: radius)
        } else {
            content
                .background(shape.fill(Color.white.opacity(0.04)))
                .overlay(shape.strokeBorder(LinearGradient(colors: [Color.white.opacity(0.28), Color.white.opacity(0.05), Color.white.opacity(0.12)],
                                                           startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1))
        }
    }
}

/// La píldora mini del pomodoro DENTRO de la app (abajo a la derecha) para las demás pestañas, solo cuando Jarvis está al frente.
/// Un clic en ella te lleva al apartado Pomodoro, que es donde se ve en grande. En ese apartado no sale (ya está ahí).
struct PomodoroOverlay: View {
    @ObservedObject var pomodoro: PomodoroStore
    @Binding var module: Module

    private var visible: Bool { pomodoro.session != nil && pomodoro.appActive && module != .pomodoro }

    var body: some View {
        Group {
            if visible {
                PomodoroFloatView(pomodoro: pomodoro, inApp: true, forceCompact: true, onOpen: { module = .pomodoro })
                    .padding(22)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: visible)
        // Al empezar un pomodoro, la app te lleva a su apartado. (Va aquí porque esta vista sí observa el pomodoro.)
        .onChange(of: pomodoro.session != nil) { _, running in
            if running { module = .pomodoro }
        }
    }
}
