import Foundation

/// File system scanner for initial indexing
actor FileScanner {

    // MARK: - Properties

    private let fileManager = FileManager.default
    private let database = FileDatabase.shared

    /// Directories to skip during scanning
    private let excludedDirectories: Set<String> = [
        ".Trash",
        ".git",
        ".svn",
        ".hg",
        "node_modules",
        ".npm",
        ".cache",
        "Library/Caches",
        "Library/Logs",
        "Library/Saved Application State",
        ".Spotlight-V100",
        ".fseventsd",
    ]

    /// File extensions to skip
    private let excludedExtensions: Set<String> = [
        "photoslibrary",
        "backupbundle",
    ]

    // MARK: - Progress Reporting

    struct ScanProgress {
        var scannedCount: Int
        var currentDirectory: String
        var isComplete: Bool
        var error: Error?
    }

    typealias ProgressHandler = @Sendable (ScanProgress) -> Void

    // MARK: - Scanning

    /// Scan a directory and index all files
    func scan(
        directory: String,
        batchSize: Int = 500,
        progress: ProgressHandler? = nil
    ) async throws {
        print("[FileScanner] Starting scan of: \(directory)")

        var batch: [FileInfo] = []
        batch.reserveCapacity(batchSize)
        var totalScanned = 0
        var lastReportedDir = directory
        var lastProgressUpdate = Date()

        let enumerator = fileManager.enumerator(
            at: URL(fileURLWithPath: directory),
            includingPropertiesForKeys: [
                .nameKey,
                .pathKey,
                .fileSizeKey,
                .fileResourceIdentifierKey,
                .creationDateKey,
                .contentModificationDateKey,
                .isDirectoryKey,
            ],
            options: [],  // Don't skip hidden files so we can see more progress
            errorHandler: { url, error in
                // Log permission errors but continue scanning
                print("[FileScanner] Error at \(url.path): \(error.localizedDescription)")
                return true
            }
        )

        guard let enumerator = enumerator else {
            print("[FileScanner] Cannot create enumerator for: \(directory)")
            throw ScanError.cannotAccessDirectory(directory)
        }

        // Report initial progress
        progress?(
            ScanProgress(
                scannedCount: 0,
                currentDirectory: directory,
                isComplete: false,
                error: nil
            ))

        for case let fileURL as URL in enumerator {
            // Check for cancellation
            try Task.checkCancellation()

            let path = fileURL.path

            // Skip excluded directories
            if shouldSkip(path: path) {
                if fileURL.hasDirectoryPath {
                    enumerator.skipDescendants()
                }
                continue
            }

            // Get file attributes
            do {
                let attributes = try fileManager.attributesOfItem(atPath: path)
                let fileInfo = FileInfo(path: path, attributes: attributes)
                batch.append(fileInfo)
                totalScanned += 1

                // Track current directory for progress
                if fileURL.hasDirectoryPath {
                    lastReportedDir = path
                }

                // Report progress every 100 files OR every 0.5 seconds
                let now = Date()
                if batch.count >= 100 || now.timeIntervalSince(lastProgressUpdate) > 0.5 {
                    // Insert current batch
                    if batch.count >= batchSize {
                        database.batchInsert(batch)
                        batch.removeAll(keepingCapacity: true)
                    }

                    progress?(
                        ScanProgress(
                            scannedCount: totalScanned,
                            currentDirectory: lastReportedDir,
                            isComplete: false,
                            error: nil
                        ))
                    lastProgressUpdate = now
                }
            } catch {
                // Skip files we can't read
                continue
            }
        }

        // Insert remaining files
        if !batch.isEmpty {
            print("[FileScanner] Inserting final batch of \(batch.count) files")
            database.batchInsert(batch)
        }

        print("[FileScanner] Scan complete. Total: \(totalScanned) files")

        progress?(
            ScanProgress(
                scannedCount: totalScanned,
                currentDirectory: directory,
                isComplete: true,
                error: nil
            ))
    }

    /// Scan a single file and add to database
    func scanFile(at path: String) {
        do {
            let attributes = try fileManager.attributesOfItem(atPath: path)
            let fileInfo = FileInfo(path: path, attributes: attributes)
            _ = database.insert(fileInfo)
        } catch {
            print("[FileScanner] Failed to scan file at \(path): \(error)")
        }
    }

    // MARK: - Helpers

    private func shouldSkip(path: String) -> Bool {
        // Skip .DS_Store files
        if path.hasSuffix(".DS_Store") {
            return true
        }

        // Check excluded directories
        for excluded in excludedDirectories {
            if path.contains("/\(excluded)/") || path.hasSuffix("/\(excluded)") {
                return true
            }
        }

        // Check excluded extensions
        let ext = (path as NSString).pathExtension.lowercased()
        if excludedExtensions.contains(ext) {
            return true
        }

        return false
    }

    // MARK: - Errors

    enum ScanError: LocalizedError {
        case cannotAccessDirectory(String)

        var errorDescription: String? {
            switch self {
            case .cannotAccessDirectory(let path):
                return "Cannot access directory: \(path)"
            }
        }
    }
}
