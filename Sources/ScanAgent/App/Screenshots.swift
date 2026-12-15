import SwiftUI
import AppKit

/// Erzeugt die Screenshots für die Doku mit erfundenen Beispieldaten.
/// Aufruf: `ScanAgent.app/Contents/MacOS/ScanAgent --screenshots <ordner> [-AppleLanguages "(en)"]`
@MainActor
enum Screenshots {
    static func renderAll(to dir: URL) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let agent = AgentController.shared
        let settings = AppSettings.shared
        // Eingeblendete Scrollleisten würden in den Bildern Knöpfe verdecken.
        UserDefaults.standard.setVolatileDomain(
            UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
                .merging(["AppleShowScrollBars": "WhenScrolling"]) { $1 },
            forName: UserDefaults.argumentDomain)
        fillDemoData(agent: agent, settings: settings)

        let first = agent.doneFiles.first?.name ?? ""
        let suggestions = [first: [
            "2026-12-12_Stadtwerke_Musterstadt_Stromrechnung_November_2026",
            "2026-12-12_Stadtwerke_Musterstadt_Abrechnung_Strom",
            "2026-12-12_Stadtwerke_Rechnung_Energie_November",
        ]]

        render(MenuBarView(), agent, settings, to: dir.appendingPathComponent("menu.png"))
        render(MenuBarView(demoSuggestions: suggestions), agent, settings,
               to: dir.appendingPathComponent("menu-suggestions.png"))
        renderSettings(tab: 0, agent, settings, to: dir.appendingPathComponent("settings-general.png"))
        renderSettings(tab: 1, agent, settings, to: dir.appendingPathComponent("settings-processing.png"))
        renderSettings(tab: 2, agent, settings, to: dir.appendingPathComponent("settings-ai.png"))
    }

    private static func fillDemoData(agent: AgentController, settings: AppSettings) {
        settings.inputFolder = "/Users/demo/Documents/Scans"
        settings.doneFolder = "/Users/demo/Documents/Scans/Done"
        settings.failedFolder = "/Users/demo/Documents/Scans/Failed"
        settings.interval = .immediate
        settings.compression = .medium
        settings.nameTemplate = AppSettings.defaultName
        settings.providerID = "ollama"
        settings.models["ollama"] = "qwen3:14b"
        settings.models["apple"] = AppleModel.modelName
        settings.sendImageToModel = false

        let names: [(String, Int64, Int64, Int)] = [
            ("2026-12-12_Stadtwerke_Musterstadt_Rechnung_Strom_November", 2_480_000, 612_000, 0),
            ("2026-12-10_Krankenkasse_Beispiel_Leistungsabrechnung_Arztbesuch", 1_930_000, 455_000, 2),
            ("2026-12-08_Musterbank_AG_Kontoauszug_November", 3_120_000, 798_000, 4),
            ("2026-12-05_Gemeinde_Musterdorf_Rechnung_Abfallgebühren_2027", 1_210_000, 301_000, 7),
            ("2026-12-01_Autohaus_Beispiel_Rechnung_Winterreifen", 2_050_000, 520_000, 11),
            ("2026-11-28_Versicherung_Muster_Police_Hausrat", 4_400_000, 1_090_000, 14),
            ("2026-11-25_Schule_Beispielstadt_Elternbrief_Projektwoche", 980_000, 260_000, 17),
        ]
        let base = Date(timeIntervalSince1970: 1_797_332_400) // 15.12.2026, 12:00
        let compression = L("%@ · %ld dpi · Qualität %ld %%", L("Mittel"), 150, 60)
        var history: [HistoryEntry] = []
        let files: [DoneFile] = names.map { name, before, after, daysAgo in
            let date = base.addingTimeInterval(-Double(daysAgo) * 86_400 - 3_600)
            var entry = HistoryEntry(originalName: "scan\(Int.random(in: 100_000...999_999)).pdf")
            entry.date = date
            entry.finalName = name + ".pdf"
            entry.sizeBefore = before
            entry.sizeAfter = after
            entry.compression = compression
            entry.model = "Ollama: qwen3:14b"
            history.append(entry)
            return DoneFile(url: URL(fileURLWithPath: "/Users/demo/Documents/Scans/Done/\(name).pdf"),
                            date: date, size: after, entry: entry)
        }
        agent.loadDemoData(files, history: history, input: 2, failed: 0)
    }

    /// Einstellungen in einem echten Fenster mit Symbolleisten-Reitern, wie in der App.
    private static func renderSettings(tab: Int, _ agent: AgentController, _ settings: AppSettings, to url: URL) {
        func item<V: View>(_ view: V, _ title: String, _ symbol: String) -> NSTabViewItem {
            let host = NSHostingController(rootView: view
                .frame(width: 560, height: 440)
                .environmentObject(agent)
                .environmentObject(settings)
                .environment(\.controlActiveState, .key))
            host.title = title
            let item = NSTabViewItem(viewController: host)
            item.label = title
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
            return item
        }
        let tabs = NSTabViewController()
        tabs.tabStyle = .toolbar
        tabs.addTabViewItem(item(GeneralSettings(), L("Allgemein"), "folder"))
        tabs.addTabViewItem(item(ProcessingSettings(), L("Verarbeitung"), "doc.richtext"))
        tabs.addTabViewItem(item(AISettings(), L("KI-Modell"), "sparkles"))
        tabs.selectedTabViewItemIndex = tab

        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.toolbarStyle = .preference
        window.title = tabs.tabViewItems[tab].label
        window.setContentSize(NSSize(width: 560, height: 440))
        capture(window, window.contentView?.superview, to: url)
    }

    /// Rendert eine Ansicht in einem unsichtbaren Fenster als PNG.
    private static func render<V: View>(_ view: V, _ agent: AgentController, _ settings: AppSettings, to url: URL) {
        let host = NSHostingView(rootView: view
            .environmentObject(agent)
            .environmentObject(settings)
            .environment(\.controlActiveState, .key)
            .background(Color(nsColor: .windowBackgroundColor)))
        let size = host.fittingSize
        host.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        capture(window, host, to: url)
    }

    /// Zeigt das Fenster außerhalb des Bildschirms (dunkles Erscheinungsbild) und speichert die Ansicht als PNG.
    private static func capture(_ window: NSWindow, _ view: NSView?, to url: URL) {
        guard let view else { return }
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.setFrameOrigin(NSPoint(x: -10_000, y: -10_000))
        window.orderFrontRegardless()
        window.makeFirstResponder(nil) // kein markierter Text im ersten Eingabefeld
        RunLoop.main.run(until: Date().addingTimeInterval(0.8))
        view.layoutSubtreeIfNeeded()
        view.display()
        if let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.cacheDisplay(in: view.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: url)
        }
        window.orderOut(nil)
    }
}
