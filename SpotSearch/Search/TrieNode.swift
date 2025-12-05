import Foundation

/// Trie (prefix tree) for fast filename prefix matching
final class TrieNode {
    var children: [Character: TrieNode] = [:]
    var fileIds: Set<Int64> = []
    var isEndOfWord: Bool = false

    /// Insert a word with associated file ID
    func insert(word: String, fileId: Int64) {
        var node = self
        for char in word.lowercased() {
            if node.children[char] == nil {
                node.children[char] = TrieNode()
            }
            node = node.children[char]!
            node.fileIds.insert(fileId)
        }
        node.isEndOfWord = true
    }

    /// Remove a file ID from all nodes matching the word
    func remove(word: String, fileId: Int64) {
        var node = self
        for char in word.lowercased() {
            guard let child = node.children[char] else { return }
            child.fileIds.remove(fileId)
            node = child
        }
    }

    /// Search for all file IDs matching the prefix
    func search(prefix: String) -> Set<Int64> {
        var node = self
        for char in prefix.lowercased() {
            guard let child = node.children[char] else {
                return []
            }
            node = child
        }
        return node.fileIds
    }

    /// Check if a word exists
    func contains(word: String) -> Bool {
        var node = self
        for char in word.lowercased() {
            guard let child = node.children[char] else {
                return false
            }
            node = child
        }
        return node.isEndOfWord
    }

    /// Get all words with a given prefix (for autocomplete)
    func autocomplete(prefix: String, limit: Int = 10) -> [String] {
        var node = self
        for char in prefix.lowercased() {
            guard let child = node.children[char] else {
                return []
            }
            node = child
        }

        var results: [String] = []
        collectWords(from: node, prefix: prefix, results: &results, limit: limit)
        return results
    }

    private func collectWords(
        from node: TrieNode, prefix: String, results: inout [String], limit: Int
    ) {
        if results.count >= limit { return }

        if node.isEndOfWord {
            results.append(prefix)
        }

        for (char, child) in node.children.sorted(by: { $0.key < $1.key }) {
            collectWords(
                from: child, prefix: prefix + String(char), results: &results, limit: limit)
        }
    }

    /// Clear all data
    func clear() {
        children.removeAll()
        fileIds.removeAll()
        isEndOfWord = false
    }
}
