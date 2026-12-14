import SwiftUI
import AppKit

@main
struct ScanAgentApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var agent = AgentController.shared
    @StateObject private var settings = AppSettings.shared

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
    }
}
