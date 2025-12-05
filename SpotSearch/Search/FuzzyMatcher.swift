import AppKit
import Foundation

/// fzf-style fuzzy matching algorithm
struct FuzzyMatcher {

    // MARK: - Scoring Constants

    private static let scoreMatch: Int = 16
    private static let scoreGapStart: Int = -3
    private static let scoreGapExtension: Int = -1

    // Bonus scores
    private static let bonusFirstCharMatch: Int = 16
    private static let bonusConsecutive: Int = 32
    private static let bonusCamel: Int = 24
    private static let bonusAfterSeparator: Int = 24
    private static let bonusWordBoundary: Int = 24

    // MARK: - Match Result

    struct MatchResult: Comparable {
        let text: String
        let score: Int
        let matchedIndices: [Int]

        static func < (lhs: MatchResult, rhs: MatchResult) -> Bool {
            lhs.score < rhs.score
        }
    }

    // MARK: - Matching

    /// Calculate fuzzy match score for a pattern against text
    static func match(pattern: String, text: String) -> MatchResult? {
        guard !pattern.isEmpty else {
            return MatchResult(text: text, score: 0, matchedIndices: [])
        }

        let patternLower = pattern.lowercased()
        let textLower = text.lowercased()
        let patternChars = Array(patternLower)
        let textChars = Array(textLower)
        let originalChars = Array(text)

        let patternLen = patternChars.count
        let textLen = textChars.count

        guard patternLen <= textLen else { return nil }

        // Quick check: all pattern chars exist in text
        var patternIdx = 0
        for textChar in textChars {
            if patternIdx < patternLen && textChar == patternChars[patternIdx] {
                patternIdx += 1
            }
        }
        if patternIdx != patternLen { return nil }

        // Calculate best match using Smith-Waterman-like algorithm
        var scores = Array(repeating: Array(repeating: 0, count: textLen), count: patternLen)
        var consecutiveBonus = Array(
            repeating: Array(repeating: 0, count: textLen), count: patternLen)

        var maxScore = Int.min
        var maxScorePos = (0, 0)

        for i in 0..<patternLen {
            var prevScore = Int.min
            var inGap = false

            for j in 0..<textLen {
                let patternChar = patternChars[i]
                let textChar = textChars[j]
                let originalChar = originalChars[j]

                if patternChar == textChar {
                    var score = scoreMatch

                    // First character bonus
                    if j == 0 {
                        score += bonusFirstCharMatch
                    }

                    // Consecutive match bonus
                    if i > 0 && j > 0 && consecutiveBonus[i - 1][j - 1] > 0 {
                        score += bonusConsecutive
                        consecutiveBonus[i][j] = consecutiveBonus[i - 1][j - 1] + 1
                    } else {
                        consecutiveBonus[i][j] = 1
                    }

                    // Word boundary bonus
                    if j > 0 {
                        let prevChar = originalChars[j - 1]

                        // After separator
                        if isSeparator(prevChar) {
                            score += bonusAfterSeparator
                        }
                        // CamelCase
                        else if originalChar.isUppercase && prevChar.isLowercase {
                            score += bonusCamel
                        }
                        // Word boundary (letter after non-letter)
                        else if originalChar.isLetter && !prevChar.isLetter {
                            score += bonusWordBoundary
                        }
                    }

                    // Add previous diagonal score
                    if i > 0 && j > 0 {
                        score += scores[i - 1][j - 1]
                    }

                    scores[i][j] = max(score, 0)
                    inGap = false
                } else {
                    consecutiveBonus[i][j] = 0

                    // Gap penalty
                    if !inGap {
                        scores[i][j] = prevScore + scoreGapStart
                        inGap = true
                    } else {
                        scores[i][j] = prevScore + scoreGapExtension
                    }

                    scores[i][j] = max(scores[i][j], 0)
                }

                prevScore = scores[i][j]

                if i == patternLen - 1 && scores[i][j] > maxScore {
                    maxScore = scores[i][j]
                    maxScorePos = (i, j)
                }
            }
        }

        // Traceback to find matched indices
        var matchedIndices: [Int] = []
        var (pi, pj) = maxScorePos

        while pi >= 0 && pj >= 0 {
            if patternChars[pi] == textChars[pj] {
                matchedIndices.append(pj)
                pi -= 1
            }
            pj -= 1
        }

        matchedIndices.reverse()

        guard matchedIndices.count == patternLen else { return nil }

        return MatchResult(text: text, score: maxScore, matchedIndices: matchedIndices)
    }

    /// Filter and sort a list of strings by fuzzy match score
    static func filter<T>(
        pattern: String,
        items: [T],
        getText: (T) -> String,
        limit: Int = 100
    ) -> [(item: T, result: MatchResult)] {
        var matches: [(item: T, result: MatchResult)] = []

        for item in items {
            let text = getText(item)
            if let result = match(pattern: pattern, text: text) {
                matches.append((item, result))
            }
        }

        // Sort by score descending
        matches.sort { $0.result.score > $1.result.score }

        return Array(matches.prefix(limit))
    }

    // MARK: - Helpers

    private static func isSeparator(_ char: Character) -> Bool {
        let separators: Set<Character> = ["/", "\\", "_", "-", ".", " ", "(", ")", "[", "]"]
        return separators.contains(char)
    }
}

// MARK: - String Extension for Highlighting

extension String {
    /// Create an attributed string with highlighted matched indices
    func highlighted(at indices: [Int], highlightColor: NSColor = .systemYellow)
        -> NSAttributedString
    {
        let attributedString = NSMutableAttributedString(string: self)

        for index in indices where index < self.count {
            let range = NSRange(location: index, length: 1)
            attributedString.addAttribute(.backgroundColor, value: highlightColor, range: range)
        }

        return attributedString
    }
}
