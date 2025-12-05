import Foundation

/// Inverted index for path-based searching
final class InvertedIndex {

    /// Maps path component tokens to file IDs
    private var index: [String: Set<Int64>] = [:]

    /// Lock for thread safety
    private let lock = NSLock()

    // MARK: - Indexing

    /// Add a file path to the index
    func add(path: String, fileId: Int64) {
        let tokens = tokenize(path)

        lock.lock()
        defer { lock.unlock() }

        for token in tokens {
            if index[token] == nil {
                index[token] = []
            }
            index[token]?.insert(fileId)
        }
    }

    /// Remove a file from the index
    func remove(path: String, fileId: Int64) {
        let tokens = tokenize(path)

        lock.lock()
        defer { lock.unlock() }

        for token in tokens {
            index[token]?.remove(fileId)
            if index[token]?.isEmpty == true {
                index.removeValue(forKey: token)
            }
        }
    }

    /// Update a file's path in the index
    func update(oldPath: String, newPath: String, fileId: Int64) {
        remove(path: oldPath, fileId: fileId)
        add(path: newPath, fileId: fileId)
    }

    // MARK: - Searching

    /// Search for files matching a path query
    func search(query: String) -> Set<Int64> {
        let queryTokens = tokenize(query)

        lock.lock()
        defer { lock.unlock() }

        guard let firstToken = queryTokens.first,
            var result = index[firstToken]
        else {
            return []
        }

        // Intersect all token matches
        for token in queryTokens.dropFirst() {
            if let matches = index[token] {
                result = result.intersection(matches)
            } else {
                return []
            }
        }

        return result
    }

    /// Search for files containing a path component
    func searchComponent(_ component: String) -> Set<Int64> {
        let normalizedComponent = component.lowercased()

        lock.lock()
        defer { lock.unlock() }

        var result: Set<Int64> = []

        for (token, fileIds) in index {
            if token.contains(normalizedComponent) {
                result.formUnion(fileIds)
            }
        }

        return result
    }

    /// Clear the entire index
    func clear() {
        lock.lock()
        defer { lock.unlock() }
        index.removeAll()
    }

    /// Get index statistics
    var statistics: (tokenCount: Int, totalFileIds: Int) {
        lock.lock()
        defer { lock.unlock() }

        let tokenCount = index.count
        let totalFileIds = index.values.reduce(0) { $0 + $1.count }
        return (tokenCount, totalFileIds)
    }

    // MARK: - Tokenization

    /// Tokenize a path into searchable components
    private func tokenize(_ path: String) -> [String] {
        // Split by path separator and common delimiters
        let components =
            path
            .lowercased()
            .components(separatedBy: CharacterSet(charactersIn: "/\\-_. "))
            .filter { !$0.isEmpty && $0.count > 1 }

        return components
    }
}
