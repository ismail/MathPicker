import Foundation

public struct SymbolUsageStat: Codable, Hashable, Sendable {
    public var count: Int
    public var lastUsedAt: TimeInterval

    public init(count: Int, lastUsedAt: TimeInterval) {
        self.count = count
        self.lastUsedAt = lastUsedAt
    }
}

public protocol RecentsPersisting: Sendable {
    func loadIDs() -> [String]
    func saveIDs(_ ids: [String])
}

public protocol UsageStatsPersisting: Sendable {
    func loadStats() -> [String: SymbolUsageStat]
    func saveStats(_ stats: [String: SymbolUsageStat])
}

public final class UserDefaultsRecentsPersistence: RecentsPersisting, UsageStatsPersisting, @unchecked Sendable {
    private let defaults: UserDefaults
    private let recentsKey: String
    private let statsKey: String

    public init(
        defaults: UserDefaults = .standard,
        key: String = "MathPicker.RecentSymbolIDs",
        statsKey: String = "MathPicker.SymbolUsageStats"
    ) {
        self.defaults = defaults
        self.recentsKey = key
        self.statsKey = statsKey
    }

    public func loadIDs() -> [String] {
        defaults.stringArray(forKey: recentsKey) ?? []
    }

    public func saveIDs(_ ids: [String]) {
        defaults.set(ids, forKey: recentsKey)
    }

    public func loadStats() -> [String: SymbolUsageStat] {
        guard let data = defaults.data(forKey: statsKey),
              let decoded = try? JSONDecoder().decode([String: SymbolUsageStat].self, from: data)
        else {
            return [:]
        }
        return decoded
    }

    public func saveStats(_ stats: [String: SymbolUsageStat]) {
        guard let data = try? JSONEncoder().encode(stats) else { return }
        defaults.set(data, forKey: statsKey)
    }
}

public final class InMemoryRecentsPersistence: RecentsPersisting, UsageStatsPersisting, @unchecked Sendable {
    private let lock = NSLock()
    private var ids: [String]
    private var stats: [String: SymbolUsageStat]

    public init(
        initialIDs: [String] = [],
        initialStats: [String: SymbolUsageStat] = [:]
    ) {
        self.ids = initialIDs
        self.stats = initialStats
    }

    public func loadIDs() -> [String] {
        lock.withLock { ids }
    }

    public func saveIDs(_ ids: [String]) {
        lock.withLock { self.ids = ids }
    }

    public func loadStats() -> [String: SymbolUsageStat] {
        lock.withLock { stats }
    }

    public func saveStats(_ stats: [String: SymbolUsageStat]) {
        lock.withLock { self.stats = stats }
    }
}

/// Manages recently used symbols and frecency (frequency + recency) scoring boosts.
@MainActor
public final class RecentsStore {
    public private(set) var recentIDs: [String]
    public private(set) var usageStats: [String: SymbolUsageStat]
    public let maxCount: Int
    private let persistence: any RecentsPersisting
    private let statsPersistence: (any UsageStatsPersisting)?

    public init(
        maxCount: Int = 12,
        persistence: any RecentsPersisting = UserDefaultsRecentsPersistence()
    ) {
        self.maxCount = max(1, maxCount)
        self.persistence = persistence
        self.statsPersistence = persistence as? any UsageStatsPersisting
        let loaded = persistence.loadIDs().filter { SymbolCatalog.byID[$0] != nil }
        self.recentIDs = Array(loaded.prefix(self.maxCount))
        self.usageStats = (persistence as? any UsageStatsPersisting)?.loadStats() ?? [:]
    }

    public var recentSymbols: [MathSymbol] {
        recentIDs.compactMap { SymbolCatalog.byID[$0] }
    }

    public func record(_ symbol: MathSymbol, now: Date = Date()) {
        var updated = recentIDs.filter { $0 != symbol.id }
        updated.insert(symbol.id, at: 0)
        if updated.count > maxCount {
            updated.removeLast(updated.count - maxCount)
        }
        recentIDs = updated
        persistence.saveIDs(updated)

        var stat = usageStats[symbol.id] ?? SymbolUsageStat(count: 0, lastUsedAt: now.timeIntervalSince1970)
        stat.count += 1
        stat.lastUsedAt = now.timeIntervalSince1970
        usageStats[symbol.id] = stat
        statsPersistence?.saveStats(usageStats)
    }

    /// Computes a bounded frecency boost map (`0...45` points) keyed by symbol ID.
    /// Recent and frequently used symbols gently rise among similarly-scored matches
    /// without overriding exact LaTeX commands or stronger prefix matches.
    public func frecencyBoosts(now: Date = Date()) -> [String: Int] {
        let nowTS = now.timeIntervalSince1970
        var boosts: [String: Int] = [:]
        boosts.reserveCapacity(usageStats.count)

        for (id, stat) in usageStats where stat.count > 0 {
            let ageHours = max(0, (nowTS - stat.lastUsedAt) / 3600.0)
            // Half-life of ~7 days so recent picks matter more than stale ones.
            let recencyDecay = exp(-ageHours / (24.0 * 7.0))
            let frequencyTerm = log2(Double(stat.count) + 1.0)
            let raw = (frequencyTerm * 14.0) * (0.4 + 0.6 * recencyDecay)
            let clamped = min(45, max(1, Int(raw.rounded())))
            boosts[id] = clamped
        }

        return boosts
    }

    public func clear() {
        recentIDs = []
        usageStats = [:]
        persistence.saveIDs([])
        statsPersistence?.saveStats([:])
    }
}
