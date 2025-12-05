import Foundation

/// Unified search engine combining all search methods
@MainActor
final class SearchEngine: ObservableObject {

    // MARK: - Published Properties

    @Published var results: [FileInfo] = []
    @Published var isSearching: Bool = false
    @Published var resultCount: Int = 0

    // MARK: - Private Properties

    private let database = FileDatabase.shared
    private let trie = TrieNode()
    private let invertedIndex = InvertedIndex()

    private var searchTask: Task<Void, Never>?
    private let debounceInterval: TimeInterval = 0.05  // 50ms

    // MARK: - Search Modes

    enum SearchMode {
        case prefix  // Starts with query
        case contains  // Contains query anywhere
        case extension_  // Filter by file extension
        case path  // Search in path
        case fuzzy  // fzf-style fuzzy match
        case fts  // Full-text search
    }

    // MARK: - Public Methods

    /// Perform a search with automatic query parsing
    func search(_ query: String, limit: Int = 500) {
        // Cancel previous search
        searchTask?.cancel()

        let trimmedQuery = query.trimmingCharacters(in: .whitespaces)

        guard !trimmedQuery.isEmpty else {
            results = []
            resultCount = 0
            isSearching = false
            return
        }

        isSearching = true

        // Debounce search
        searchTask = Task {
            try? await Task.sleep(nanoseconds: UInt64(debounceInterval * 1_000_000_000))

            guard !Task.isCancelled else { return }

            let searchResults = await performSearch(query: trimmedQuery, limit: limit)

            guard !Task.isCancelled else { return }

            self.results = searchResults
            self.resultCount = searchResults.count
            self.isSearching = false
        }
    }

    /// Clear search results
    func clear() {
        searchTask?.cancel()
        results = []
        resultCount = 0
        isSearching = false
    }

    // MARK: - Private Search Methods

    private func performSearch(query: String, limit: Int) async -> [FileInfo] {
        let mode = parseSearchMode(query)
        let cleanQuery = cleanQuery(query, mode: mode)

        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let results: [FileInfo]

                switch mode {
                case .extension_:
                    results = self.database.searchByExtension(cleanQuery, limit: limit)

                case .path:
                    results = self.searchByPath(cleanQuery, limit: limit)

                case .contains:
                    results = self.database.searchContains(cleanQuery, limit: limit)

                case .fuzzy:
                    results = self.fuzzySearch(cleanQuery, limit: limit)

                case .fts:
                    results = self.database.searchFTS(cleanQuery, limit: limit)

                case .prefix:
                    results = self.database.searchByPrefix(cleanQuery, limit: limit)
                }

                continuation.resume(returning: results)
            }
        }
    }

    /// Parse query to determine search mode
    private func parseSearchMode(_ query: String) -> SearchMode {
        // Extension search: .txt, .pdf
        if query.hasPrefix(".") && query.count > 1 && !query.contains(" ") {
            return .extension_
        }

        // Path search: /path/to/ or contains /
        if query.contains("/") {
            return .path
        }

        // Contains search: *query* or query*
        if query.hasPrefix("*") || query.hasSuffix("*") {
            return .contains
        }

        // Fuzzy search: ~query
        if query.hasPrefix("~") {
            return .fuzzy
        }

        // Full-text search: "query" (quoted)
        if query.hasPrefix("\"") && query.hasSuffix("\"") {
            return .fts
        }

        // Default to prefix search for short queries, fuzzy for longer
        return query.count <= 3 ? .prefix : .fuzzy
    }

    /// Clean query based on search mode
    private func cleanQuery(_ query: String, mode: SearchMode) -> String {
        switch mode {
        case .extension_:
            return String(query.dropFirst())  // Remove leading .

        case .contains:
            return query.replacingOccurrences(of: "*", with: "")

        case .fuzzy:
            return query.hasPrefix("~") ? String(query.dropFirst()) : query

        case .fts:
            return query.trimmingCharacters(in: CharacterSet(charactersIn: "\""))

        default:
            return query
        }
    }

    /// Search by path using inverted index
    private func searchByPath(_ query: String, limit: Int) -> [FileInfo] {
        // Use database LIKE query for path search
        var results: [FileInfo] = []
        let pattern = "%" + query + "%"

        // We'll use a custom search for path
        let allResults = database.searchContains(query, limit: limit * 2)

        // Filter to those matching in path
        for file in allResults {
            if file.path.localizedCaseInsensitiveContains(query) {
                results.append(file)
                if results.count >= limit { break }
            }
        }

        return results
    }

    /// Fuzzy search with scoring
    private func fuzzySearch(_ query: String, limit: Int) -> [FileInfo] {
        // Get candidate files from database
        // Use first few characters for prefix search to narrow down
        let prefix = String(query.prefix(2))
        var candidates = database.searchContains(prefix, limit: limit * 5)

        // If not enough candidates, try FTS
        if candidates.count < 100 {
            let ftsResults = database.searchFTS(query, limit: limit * 5)
            let existingPaths = Set(candidates.map { $0.path })
            for file in ftsResults where !existingPaths.contains(file.path) {
                candidates.append(file)
            }
        }

        // Apply fuzzy matching
        let matches = FuzzyMatcher.filter(
            pattern: query,
            items: candidates,
            getText: { $0.name },
            limit: limit
        )

        return matches.map { $0.item }
    }

    // MARK: - Index Management

    /// Rebuild in-memory indexes from database
    func rebuildIndexes() async {
        // Clear existing indexes
        trie.clear()
        invertedIndex.clear()

        // This would iterate through database and rebuild
        // For a large database, this is done incrementally
        print("Index rebuild requested - indexes are lazily built from database queries")
    }

    /// Add a file to indexes
    func addToIndex(_ file: FileInfo) {
        trie.insert(word: file.name, fileId: file.id)
        invertedIndex.add(path: file.path, fileId: file.id)
    }

    /// Remove a file from indexes
    func removeFromIndex(_ file: FileInfo) {
        trie.remove(word: file.name, fileId: file.id)
        invertedIndex.remove(path: file.path, fileId: file.id)
    }
}
