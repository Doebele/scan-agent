import SwiftUI
import AppKit

/// Hält das Menüleisten-Fenster direkt unter der Menüleiste.
///
/// Bei `MenuBarExtra(.window)` merkt sich macOS beim Verkleinern des Inhalts die alte
/// Unterkante. Wird die Liste kürzer (z. B. nach dem Löschen von Dokumenten), rutscht das
/// Fenster dadurch nach unten und hängt mit großem Abstand unter der Menüleiste.
/// Diese Hilfsansicht setzt die Oberkante nach jeder Größenänderung und bei jedem Öffnen
/// wieder an die Menüleiste.
struct WindowAnchor: NSViewRepresentable {
    func makeNSView(context: Context) -> AnchorView { AnchorView() }
    func updateNSView(_ nsView: AnchorView, context: Context) { nsView.pin() }

    final class AnchorView: NSView {
        private var observers: [NSObjectProtocol] = []

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = []
            guard let window else { return }
            for name in [NSWindow.didResizeNotification, NSWindow.didBecomeKeyNotification,
                         NSWindow.didChangeOcclusionStateNotification] {
                observers.append(NotificationCenter.default.addObserver(
                    forName: name, object: window, queue: .main) { [weak self] _ in self?.pin() })
            }
            pin()
        }

        deinit { observers.forEach(NotificationCenter.default.removeObserver) }

        /// Oberkante des Fensters an die Unterkante der Menüleiste setzen.
        func pin() {
            guard let window, let screen = window.screen ?? NSScreen.main else { return }
            let top = screen.visibleFrame.maxY
            var frame = window.frame
            guard abs(frame.maxY - top) > 1 else { return }
            frame.origin.y = top - frame.height
            window.setFrameOrigin(frame.origin)
        }
    }
}
