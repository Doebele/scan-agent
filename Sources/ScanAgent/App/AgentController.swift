import Foundation
import Combine

/// Steuert den Agenten: Ordner überwachen, Dateien nacheinander verarbeiten, Status fürs Menü.
@MainActor
final class AgentController: ObservableObject {
    static let shared = AgentController()

    enum Status: Equatable {
        case idle, working(String), paused, error(String)

        var label: String {
            switch self {
            case .idle: return "Läuft · wartet auf Scans"
            case .working(let name): return "Verarbeite \(name)"
            case .paused: return "Pausiert"
            case .error(let msg): return msg
            }
        }
    }

    @Published private(set) var status: Status = .idle
    @Published private(set) var history: [HistoryEntry] = []
    @Published private(set) var inputCount = 0
    @Published private(set) var doneCount = 0
    @Published private(set) var failedCount = 0
    @Published var isPaused = false {
        didSet { status = isPaused ? .paused : .idle; if !isPaused { scan() } }
    }

    private let settings = AppSettings.shared
    private var watcher: DispatchSourceFileSystemObject?
    private var timer: Timer?
    private var isProcessing = false
    /// Zuletzt gesehene Größe je Datei: erst verarbeiten, wenn der Scanner fertig geschrieben hat.
    private var seen: [String: (size: Int64, since: Date)] = [:]
    private var cancellables = Set<AnyCancellable>()

    private init() {
        history = HistoryStore.load()
        settings.$inputFolder.combineLatest(settings.$interval)
            .debounce(for: .milliseconds(300), scheduler: RunLoop.main)
            .sink { [weak self] _, _ in self?.restart() }
            .store(in: &cancellables)
    }

    // MARK: Überwachung

    func restart() {
        watcher?.cancel(); watcher = nil
        timer?.invalidate(); timer = nil

        let folder = settings.inputFolder
        if settings.interval == .immediate {
            let fd = open(folder, O_EVTONLY)
            if fd >= 0 {
                let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename], queue: .main)
                source.setEventHandler { [weak self] in Task { @MainActor in self?.scan() } }
                source.setCancelHandler { close(fd) }
                source.resume()
                watcher = source
            }
        }
        // Auch im Modus „Sofort“ jede Minute nachsehen (z. B. nach Ruhezustand oder KI-Ausfall).
        let seconds = settings.interval == .immediate ? 60 : TimeInterval(settings.interval.rawValue)
        timer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.scan() }
        }
        scan()
    }

    /// Ordner prüfen („Jetzt prüfen“ im Menü ruft das ebenfalls auf).
    func scan() {
        updateCounts()
        guard !isPaused, !isProcessing else { return }

        let now = Date()
        var ready: [URL] = []
        var waiting = false
        for url in inputFiles() {
            let size = Processor.fileSize(url)
            if let prev = seen[url.path], prev.size == size, size > 0 {
                if now.timeIntervalSince(prev.since) >= 3 { ready.append(url) } else { waiting = true }
            } else {
                seen[url.path] = (size, now)
                waiting = true
            }
        }
        if waiting {
            // Datei wird evtl. noch geschrieben: in 4 Sekunden nochmal schauen.
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in self?.scan() }
        }
        guard !ready.isEmpty else { return }
        Task { await processQueue(ready) }
    }

    private func processQueue(_ urls: [URL]) async {
        isProcessing = true
        defer { isProcessing = false; updateCounts() }

        for url in urls where FileManager.default.fileExists(atPath: url.path) {
            if isPaused { break }
            status = .working(url.lastPathComponent)
            let config = settings.snapshot()
            do {
                let entry = try await Processor.process(url, config: config)
                seen[url.path] = nil
                add(entry)
                status = .idle
            } catch let error as RetryLaterError {
                // Datei bleibt im Eingang; beim nächsten Durchlauf neuer Versuch.
                status = .error(error.localizedDescription)
                return
            } catch {
                Processor.moveToFailed(url, config: config)
                seen[url.path] = nil
                var entry = HistoryEntry(originalName: url.lastPathComponent)
                entry.error = error.localizedDescription
                add(entry)
                status = .error("Fehler bei \(url.lastPathComponent)")
            }
            updateCounts()
        }
    }

    private func add(_ entry: HistoryEntry) {
        history.insert(entry, at: 0)
        if history.count > 200 { history.removeLast(history.count - 200) }
        HistoryStore.save(history)
    }

    // MARK: Ordner zählen

    private func inputFiles() -> [URL] {
        files(in: settings.inputFolder).filter { PDFTools.supportedExtensions.contains($0.pathExtension.lowercased()) }
    }

    private func updateCounts() {
        inputCount = inputFiles().count
        doneCount = files(in: settings.doneFolder).filter { $0.pathExtension.lowercased() == "pdf" }.count
        failedCount = files(in: settings.failedFolder).count
    }

    /// Nur Dateien direkt im Ordner, keine Unterordner und keine versteckten Dateien.
    private func files(in path: String) -> [URL] {
        let url = URL(fileURLWithPath: path)
        let items = (try? FileManager.default.contentsOfDirectory(
            at: url, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles])) ?? []
        return items.filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
}

/// Verlauf als JSON unter ~/Library/Application Support/ScanAgent.
enum HistoryStore {
    private static var url: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ScanAgent", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("history.json")
    }

    static func load() -> [HistoryEntry] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([HistoryEntry].self, from: data)) ?? []
    }

    static func save(_ entries: [HistoryEntry]) {
        if let data = try? JSONEncoder().encode(entries) { try? data.write(to: url, options: .atomic) }
    }
}
