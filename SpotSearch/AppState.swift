import Combine
import SwiftUI

/// Global application state
@MainActor
final class AppState: ObservableObject {

    // MARK: - Singleton
    static let shared = AppState()

    // MARK: - Published Properties

    @Published var searchQuery: String = ""
    @Published var isIndexing: Bool = false
    @Published var indexProgress: Double = 0
    @Published var indexedFileCount: Int = 0
    @Published var statusMessage: String = "Ready"
    @Published var currentScanningPath: String = ""

    // Onboarding
    @Published var hasCompletedOnboarding: Bool = false

    // Settings
    @Published var monitoredDirectories: [String] = []
    @Published var launchAtLogin: Bool = false
    @Published var showHiddenFiles: Bool = false

    // MARK: - Components

    let searchEngine = SearchEngine()
    let database = FileDatabase.shared
    private var scanner: FileScanner?
    private var monitor: FSEventsMonitor?

    // MARK: - Initialization

    private init() {
        loadSettings()

        // Check if onboarding was completed
        hasCompletedOnboarding = UserDefaults.standard.bool(forKey: "hasCompletedOnboarding")

        // Setup monitoring if we have directories
        if hasCompletedOnboarding && !monitoredDirectories.isEmpty {
            setupMonitoring()
            indexedFileCount = database.count()
        }
    }

    // MARK: - Indexing

    /// Start initial file indexing
    func startIndexing() async {
        print("[AppState] startIndexing() called")
        print("[AppState] monitoredDirectories: \(monitoredDirectories)")

        // Set indexing state
        isIndexing = true
        indexProgress = 0
        statusMessage = "Preparing to scan..."
        currentScanningPath = ""

        // Clear existing data
        print("[AppState] Clearing database...")
        database.clearAll()

        let scanner = FileScanner()
        self.scanner = scanner

        let totalDirectories = monitoredDirectories.count
        var completedDirectories = 0

        print("[AppState] Starting to scan \(totalDirectories) directories")

        for directory in monitoredDirectories {
            print("[AppState] Scanning directory: \(directory)")
            statusMessage = "Scanning \(directory)..."
            currentScanningPath = directory

            do {
                try await scanner.scan(directory: directory) { [weak self] progress in
                    Task { @MainActor in
                        self?.indexedFileCount = progress.scannedCount
                        self?.currentScanningPath = progress.currentDirectory
                        self?.statusMessage = "Scanned \(progress.scannedCount) files..."

                        // Calculate overall progress
                        let directoryProgress =
                            Double(completedDirectories) / Double(totalDirectories)
                        let currentProgress = progress.isComplete ? 1.0 : 0.5
                        self?.indexProgress =
                            directoryProgress + (currentProgress / Double(totalDirectories))
                    }
                }
                completedDirectories += 1
                print("[AppState] Completed directory: \(directory)")
            } catch {
                print("[AppState] Scan error for \(directory): \(error)")
            }
        }

        indexedFileCount = database.count()
        print("[AppState] Final file count: \(indexedFileCount)")

        isIndexing = false
        indexProgress = 1.0
        currentScanningPath = ""
        statusMessage = "Indexed \(indexedFileCount.formatted()) files"

        // Mark onboarding as complete and save
        hasCompletedOnboarding = true
        UserDefaults.standard.set(true, forKey: "hasCompletedOnboarding")

        // Setup monitoring after indexing is complete
        setupMonitoring()

        // Rebuild search indexes
        await searchEngine.rebuildIndexes()
        print("[AppState] startIndexing() completed")
    }

    /// Rebuild the entire index
    func rebuildIndex() async {
        await startIndexing()
    }

    // MARK: - Monitoring

    private func setupMonitoring() {
        guard !monitoredDirectories.isEmpty else { return }

        monitor = FSEventsMonitor(paths: monitoredDirectories) { [weak self] event in
            Task { @MainActor in
                self?.handleFSEvent(event)
            }
        }
        monitor?.start()
    }

    private func handleFSEvent(_ event: FSEventsMonitor.FSEvent) {
        switch event {
        case .created(let path), .directoryCreated(let path):
            Task {
                await FileScanner().scanFile(at: path)
            }

        case .deleted(let path):
            database.delete(path: path)

        case .directoryDeleted(let path):
            database.deleteDirectory(path: path)

        case .renamed(let path):
            // For rename, check if file exists
            if FileManager.default.fileExists(atPath: path) {
                Task {
                    await FileScanner().scanFile(at: path)
                }
            } else {
                database.delete(path: path)
            }

        case .modified(let path):
            Task {
                await FileScanner().scanFile(at: path)
            }

        case .rootChanged:
            // Handle volume changes if needed
            break
        }

        // Update count
        indexedFileCount = database.count()
    }

    // MARK: - Settings

    private func loadSettings() {
        if let dirs = UserDefaults.standard.stringArray(forKey: "monitoredDirectories"),
            !dirs.isEmpty
        {
            monitoredDirectories = dirs
        }
        launchAtLogin = UserDefaults.standard.bool(forKey: "launchAtLogin")
        showHiddenFiles = UserDefaults.standard.bool(forKey: "showHiddenFiles")
    }

    func saveSettings() {
        UserDefaults.standard.set(monitoredDirectories, forKey: "monitoredDirectories")
        UserDefaults.standard.set(launchAtLogin, forKey: "launchAtLogin")
        UserDefaults.standard.set(showHiddenFiles, forKey: "showHiddenFiles")
    }

    /// Update monitored directories and restart monitoring
    func updateMonitoredDirectories(_ directories: [String]) {
        monitoredDirectories = directories
        saveSettings()

        monitor?.stop()
        setupMonitoring()
    }

    /// Reset onboarding (for testing or re-setup)
    func resetOnboarding() {
        hasCompletedOnboarding = false
        UserDefaults.standard.set(false, forKey: "hasCompletedOnboarding")
        monitoredDirectories = []
        database.clearAll()
        indexedFileCount = 0
    }
}
