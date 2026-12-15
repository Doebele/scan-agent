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
            case .idle: return L("Läuft · wartet auf Scans")
            case .working(let name): return L("Verarbeite %@", name)
            case .paused: return L("Pausiert")
            case .error(let msg): return msg
            }
        }
    }

    @Published private(set) var status: Status = .idle
    @Published private(set) var history: [HistoryEntry] = []
    @Published private(set) var inputCount = 0
    @Published private(set) var doneFiles: [DoneFile] = []
    var doneCount: Int { doneFiles.count }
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
        guard !AppSettings.demoMode else { return }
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
        guard !AppSettings.demoMode else { return }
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
                status = .error(L("Fehler bei %@", url.lastPathComponent))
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
        refreshDoneFiles()
        failedCount = files(in: settings.failedFolder).count
    }

    /// Alle PDFs im Done-Ordner, neueste zuerst, mit Infos aus dem Verlauf.
    func refreshDoneFiles() {
        guard !AppSettings.demoMode else { return }
        let byName = Dictionary(history.compactMap { e in e.finalName.map { ($0, e) } }, uniquingKeysWith: { a, _ in a })
        doneFiles = files(in: settings.doneFolder)
            .filter { $0.pathExtension.lowercased() == "pdf" }
            .map { url in
                let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
                return DoneFile(url: url, date: values?.contentModificationDate ?? .distantPast,
                                size: Int64(values?.fileSize ?? 0), entry: byName[url.lastPathComponent])
            }
            .sorted { $0.date > $1.date }
    }

    /// Beispieldaten für Screenshots (keine echten Dateien).
    func loadDemoData(_ files: [DoneFile], history: [HistoryEntry], input: Int, failed: Int) {
        doneFiles = files
        self.history = history
        inputCount = input
        failedCount = failed
        status = .idle
    }

    // MARK: Nachträglich umbenennen

    /// Holt neue Namensvorschläge für eine Datei im Done-Ordner.
    func newSuggestions(for file: DoneFile) async throws -> [String] {
        let config = settings.snapshot()
        let url = file.url
        return try await Task.detached {
            let doc = try PDFTools.load(url)
            let ocr = try OCR.recognize(doc) // nutzt die Textebene, falls vorhanden
            let client = AIClient(provider: config.provider, baseURL: config.baseURL,
                                  apiKey: config.apiKey, model: config.model)
            let image = (config.sendImage || ocr.fullText.count < 20) ? PDFTools.previewJPEG(doc) : nil
            let current = url.deletingPathExtension().lastPathComponent
            // Mindestens 2 Vorschläge: notfalls ein zweites Mal fragen.
            var names: [String] = []
            for _ in 0..<2 where names.count < 2 {
                let list = try await NameSuggester.suggest(text: ocr.fullText, imageJPEG: image,
                                                           client: client, avoid: current)
                for n in list.map({ $0.fileName(template: config.nameTemplate) })
                where !n.isEmpty && n != current && !names.contains(n) { names.append(n) }
            }
            return Array(names.prefix(3))
        }.value
    }

    /// Benennt eine Datei im Done-Ordner um. Gibt bei Erfolg nil zurück, sonst eine Fehlermeldung.
    @discardableResult
    func rename(_ file: DoneFile, to newName: String) -> String? {
        let name = FileNamer.tidy(FileNamer.clean(newName.hasSuffix(".pdf") ? String(newName.dropLast(4)) : newName))
        guard !name.isEmpty else { return L("Der Name darf nicht leer sein.") }
        guard name != file.url.deletingPathExtension().lastPathComponent else { return nil }
        let folder = file.url.deletingLastPathComponent()
        let target = FileNamer.uniqueURL(in: folder, name: name)
        do {
            try FileManager.default.moveItem(at: file.url, to: target)
        } catch {
            return L("Umbenennen fehlgeschlagen: %@", error.localizedDescription)
        }
        if let i = history.firstIndex(where: { $0.finalName == file.url.lastPathComponent }) {
            history[i].finalName = target.lastPathComponent
            HistoryStore.save(history)
        }
        refreshDoneFiles()
        return nil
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

/// Eine Datei im Done-Ordner.
struct DoneFile: Identifiable, Hashable {
    var id: String { url.path }
    let url: URL
    let date: Date
    let size: Int64
    let entry: HistoryEntry?

    var name: String { url.deletingPathExtension().lastPathComponent }

    static func == (a: DoneFile, b: DoneFile) -> Bool { a.url == b.url && a.date == b.date && a.size == b.size }
    func hash(into h: inout Hasher) { h.combine(url) }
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
