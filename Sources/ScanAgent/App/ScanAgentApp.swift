import SwiftUI
import AppKit

@main
struct ScanAgentApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var agent = AgentController.shared
    @StateObject private var settings = AppSettings.shared

    init() {
        if CommandLine.arguments.contains("--screenshots") { AppSettings.demoMode = true }
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarView()
                .environmentObject(agent)
                .environmentObject(settings)
        } label: {
            Image(systemName: menuIcon)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environmentObject(settings)
                .environmentObject(agent)
        }
    }

    private var menuIcon: String {
        switch agent.status {
        case .idle: return "doc.text.viewfinder"
        case .working: return "arrow.triangle.2.circlepath.doc.on.clipboard"
        case .paused: return "pause.circle"
        case .error: return "exclamationmark.triangle"
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Nur in der Menüleiste, kein Dock-Symbol.
        NSApp.setActivationPolicy(.accessory)
        // ScanAgent --screenshots <ordner>: Doku-Screenshots mit Beispieldaten erzeugen und beenden.
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--screenshots") {
            let dir = i + 1 < args.count ? args[i + 1] : "screenshots"
            Task { @MainActor in
                Screenshots.renderAll(to: URL(fileURLWithPath: dir))
                NSApp.terminate(nil)
            }
        }
    }
}
