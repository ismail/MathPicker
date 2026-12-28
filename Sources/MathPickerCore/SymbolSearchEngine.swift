import Foundation

public struct SymbolSearchEngine: Sendable {
    private struct IndexedString: Sendable {
        let originalBytes: [UInt8]
        let lowerBytes: [UInt8]
        let words: [[UInt8]]

        init(_ text: String, includeWords: Bool = false) {
            self.originalBytes = Array(text.utf8)
            let bytes = Array(text.lowercased().utf8)
            self.lowerBytes = bytes
            if includeWords {
                self.words = Self.splitASCIIWords(bytes)
            } else {
                self.words = []
            }
        }

        private static func splitASCIIWords(_ bytes: [UInt8]) -> [[UInt8]] {
            var result: [[UInt8]] = []
            var start: Int? = nil
            for (idx, b) in bytes.enumerated() {
                let isWordChar = (b >= 97 && b <= 122) || (b >= 48 && b <= 57) || b >= 128
                if isWordChar {
                    if start == nil { start = idx }
                } else if let s = start {
                    result.append(Array(bytes[s..<idx]))
                    start = nil
                }
            }
            if let s = start {
                result.append(Array(bytes[s..<bytes.count]))
            }
            return result
        }
    }

    private struct IndexedSymbol: Sendable {
        let symbol: MathSymbol
        let glyphBytes: [UInt8]
        let catalogIndex: Int
        let latex: [IndexedString]
        let shortcuts: [IndexedString]
        let name: IndexedString
        let keywords: [IndexedString]
    }

    public let symbols: [MathSymbol]
    private let index: [IndexedSymbol]

    public init(symbols: [MathSymbol] = SymbolCatalog.all) {
        self.symbols = symbols
        self.index = symbols.enumerated().map { offset, symbol in
            IndexedSymbol(
                symbol: symbol,
                glyphBytes: Array(symbol.glyph.utf8),
                catalogIndex: offset,
                latex: symbol.latexCommands.map { IndexedString($0) },
                shortcuts: symbol.shortcuts.map { IndexedString($0) },
                name: IndexedString(symbol.name, includeWords: true),
                keywords: symbol.keywords.map { IndexedString($0, includeWords: true) }
            )
        }
    }

    /// Searches and ranks symbols for a user query.
    public func search(
        _ rawQuery: String,
        in category: MathCategory? = nil,
        recentIDs: [String] = [],
        frecencyBoosts: [String: Int] = [:]
    ) -> [MathSymbol] {
        let trimmed = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            if let category {
                return symbols.filter { $0.category == category }
            }
            return symbols
        }

        let variants = normalize(trimmed)
        let recentRank: [String: Int] = recentIDs.isEmpty
            ? [:]
            : Dictionary(uniqueKeysWithValues: recentIDs.enumerated().map { ($0.element, $0.offset) })

        let rawOrigBytes = Array(trimmed.utf8)
        let rawLowerBytes = Array(trimmed.lowercased().utf8)
        let rawHasLeadingSlash = rawOrigBytes.first == 92 // '\'
        let withSlashOrigBytes = rawHasLeadingSlash ? rawOrigBytes : ([92] + rawOrigBytes)
        let withSlashLowerBytes = rawHasLeadingSlash ? rawLowerBytes : ([92] + rawLowerBytes)

        var scored: [(symbol: MathSymbol, score: Int, catalogIndex: Int)] = []
        scored.reserveCapacity(64)

        for entry in index {
            if let category, entry.symbol.category != category {
                continue
            }

            var bestScore = scoreExactLatex(
                entry: entry,
                rawOrigBytes: rawOrigBytes,
                rawLowerBytes: rawLowerBytes,
                rawHasLeadingSlash: rawHasLeadingSlash,
                withSlashOrigBytes: withSlashOrigBytes,
                withSlashLowerBytes: withSlashLowerBytes
            )

            if bestScore < 990 {
                for variant in variants {
                    let s = score(
                        entry: entry,
                        origBytes: variant.originalBytes,
                        lowerBytes: variant.lowerBytes,
                        currentBest: bestScore
                    )
                    if s > bestScore {
                        bestScore = s
                        if bestScore >= 1_000 { break }
                    }
                }
            }

            if bestScore > 0 {
                if bestScore < 940, let boost = frecencyBoosts[entry.symbol.id] {
                    bestScore += boost
                }
                scored.append((entry.symbol, bestScore, entry.catalogIndex))
            }
        }

        scored.sort { lhs, rhs in
            if lhs.score != rhs.score {
                return lhs.score > rhs.score
            }
            let lhsRecent = recentRank[lhs.symbol.id]
            let rhsRecent = recentRank[rhs.symbol.id]
            switch (lhsRecent, rhsRecent) {
            case let (l?, r?) where l != r:
                return l < r
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            default:
                return lhs.catalogIndex < rhs.catalogIndex
            }
        }

        return scored.map(\.symbol)
    }

    // MARK: - Query Normalization

    private func normalize(_ trimmed: String) -> [IndexedString] {
        var variants: [IndexedString] = [IndexedString(trimmed)]

        if trimmed.contains("\\") || trimmed.contains("{") || trimmed.contains("}") {
            let noSlashes = trimmed.replacingOccurrences(of: "\\", with: "")
            let spaced = noSlashes
                .replacingOccurrences(of: "{", with: " ")
                .replacingOccurrences(of: "}", with: " ")
                .split(whereSeparator: \.isWhitespace)
                .joined(separator: " ")
            let compact = noSlashes
                .replacingOccurrences(of: "{", with: "")
                .replacingOccurrences(of: "}", with: "")
                .trimmingCharacters(in: .whitespaces)

            for candidate in [spaced, compact] where !candidate.isEmpty {
                let bytes = Array(candidate.utf8)
                if !variants.contains(where: { $0.originalBytes == bytes }) {
                    variants.append(IndexedString(candidate))
                }
            }
        }

        return variants
    }

    // MARK: - Fast Byte-Level Scoring

    private func scoreExactLatex(
        entry: IndexedSymbol,
        rawOrigBytes: [UInt8],
        rawLowerBytes: [UInt8],
        rawHasLeadingSlash: Bool,
        withSlashOrigBytes: [UInt8],
        withSlashLowerBytes: [UInt8]
    ) -> Int {
        var best = 0
        for item in entry.latex {
            if item.originalBytes == rawOrigBytes {
                return 990
            } else if item.originalBytes == withSlashOrigBytes {
                best = max(best, 975)
            } else if item.lowerBytes == rawLowerBytes {
                best = max(best, 940)
            } else if item.lowerBytes == withSlashLowerBytes {
                best = max(best, 925)
            } else if rawHasLeadingSlash, best < 720, Self.bytesHasPrefix(item.lowerBytes, rawLowerBytes) {
                let penalty = min(40, max(0, item.lowerBytes.count - rawLowerBytes.count) * 2)
                best = max(best, 720 - penalty)
            }
        }
        return best
    }

    private func score(
        entry: IndexedSymbol,
        origBytes: [UInt8],
        lowerBytes: [UInt8],
        currentBest: Int
    ) -> Int {
        if entry.glyphBytes == origBytes {
            return 1_000
        }

        let symbol = entry.symbol
        let queryLen = lowerBytes.count
        let broadPenalty = symbol.priority * 25
        var best = currentBest

        // 1. Shortcuts
        if best < 950 {
            for item in entry.shortcuts {
                if item.originalBytes == origBytes {
                    let tierPenalty = queryLen == 1 ? broadPenalty : 0
                    best = max(best, 950 - tierPenalty)
                } else if item.lowerBytes == lowerBytes {
                    let tierPenalty = queryLen == 1 ? broadPenalty : (symbol.priority * 5)
                    best = max(best, 900 - tierPenalty)
                } else if best < 680, Self.bytesHasPrefix(item.lowerBytes, lowerBytes) {
                    let lengthPenalty = min(40, max(0, item.lowerBytes.count - queryLen) * 2)
                    best = max(best, 680 - lengthPenalty - symbol.priority * 10)
                } else if queryLen >= 2, best < 400, Self.bytesContains(item.lowerBytes, lowerBytes) {
                    best = max(best, 400 - symbol.priority * 10)
                } else if best < 280, let fuzzy = Self.fuzzyScore(queryBytes: lowerBytes, targetBytes: item.lowerBytes) {
                    best = max(best, 240 + fuzzy - symbol.priority * 10)
                }
            }
        }

        // 2. Display name
        if best < 860 {
            let name = entry.name
            if name.lowerBytes == lowerBytes {
                best = max(best, 860 - symbol.priority * 10)
            } else if best < 610, Self.bytesHasPrefix(name.lowerBytes, lowerBytes) {
                let lengthPenalty = min(40, max(0, name.lowerBytes.count - queryLen))
                best = max(best, 610 - lengthPenalty - symbol.priority * 12)
            } else if best < 520, name.words.contains(where: { Self.bytesHasPrefix($0, lowerBytes) }) {
                best = max(best, (queryLen == 1 ? 500 : 520) - symbol.priority * 15)
            } else if queryLen >= 2, best < 380, Self.bytesContains(name.lowerBytes, lowerBytes) {
                best = max(best, 380 - symbol.priority * 12)
            } else if best < 250, let fuzzy = Self.fuzzyScore(queryBytes: lowerBytes, targetBytes: name.lowerBytes) {
                best = max(best, 210 + fuzzy - symbol.priority * 12)
            }
        }

        // 3. Keywords
        if best < 800 {
            for item in entry.keywords {
                if item.originalBytes == origBytes {
                    best = max(best, 800 - broadPenalty)
                } else if item.lowerBytes == lowerBytes {
                    best = max(best, 760 - broadPenalty)
                } else if best < 550, Self.bytesHasPrefix(item.lowerBytes, lowerBytes) {
                    let lengthPenalty = min(35, max(0, item.lowerBytes.count - queryLen))
                    best = max(best, 550 - lengthPenalty - symbol.priority * 15)
                } else if queryLen >= 2, best < 470, item.words.contains(where: { Self.bytesHasPrefix($0, lowerBytes) }) {
                    best = max(best, 470 - symbol.priority * 15)
                } else if queryLen >= 2, best < 350, Self.bytesContains(item.lowerBytes, lowerBytes) {
                    best = max(best, 350 - symbol.priority * 15)
                } else if best < 230, let fuzzy = Self.fuzzyScore(queryBytes: lowerBytes, targetBytes: item.lowerBytes) {
                    best = max(best, 190 + fuzzy - symbol.priority * 15)
                }
            }
        }

        return max(0, best)
    }

    // MARK: - Zero-Allocation Byte Helpers

    @inline(__always)
    private static func bytesHasPrefix(_ haystack: [UInt8], _ prefix: [UInt8]) -> Bool {
        let pCount = prefix.count
        guard pCount > 0, haystack.count >= pCount else { return false }
        for i in 0..<pCount where haystack[i] != prefix[i] {
            return false
        }
        return true
    }

    @inline(__always)
    private static func bytesContains(_ haystack: [UInt8], _ needle: [UInt8]) -> Bool {
        let nCount = needle.count
        let hCount = haystack.count
        guard nCount > 0, hCount >= nCount else { return false }
        let first = needle[0]
        let limit = hCount - nCount
        var i = 0
        while i <= limit {
            if haystack[i] == first {
                var j = 1
                while j < nCount && haystack[i + j] == needle[j] {
                    j += 1
                }
                if j == nCount {
                    return true
                }
            }
            i += 1
        }
        return false
    }

    private static func fuzzyScore(queryBytes: [UInt8], targetBytes: [UInt8]) -> Int? {
        let qCount = queryBytes.count
        let tCount = targetBytes.count
        guard qCount >= 3, tCount > qCount else {
            return nil
        }

        let firstByte = queryBytes[0]
        var initial = -1
        if targetBytes[0] == firstByte {
            initial = 0
        } else {
            let limit = tCount - qCount
            if limit >= 1 {
                for idx in 1...limit where targetBytes[idx - 1] == 32 && targetBytes[idx] == firstByte {
                    initial = idx
                    break
                }
            }
        }
        guard initial >= 0 else { return nil }

        let maxAllowedGap = max(3, qCount)
        var qIdx = 1
        var tIdx = initial + 1
        var totalGap = 0
        var consecutiveMatches = 1

        while qIdx < qCount && tIdx < tCount {
            if targetBytes[tIdx] == queryBytes[qIdx] {
                qIdx += 1
                consecutiveMatches += 1
            } else {
                totalGap += 1
                if totalGap > maxAllowedGap {
                    return nil
                }
                consecutiveMatches = 0
            }
            tIdx += 1
        }

        guard qIdx == qCount else { return nil }
        return max(1, 30 - totalGap * 4 + min(10, consecutiveMatches * 2))
    }
}
