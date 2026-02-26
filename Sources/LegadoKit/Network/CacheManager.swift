import Foundation

/// Port of Legado's CacheManager — in-memory key-value cache with TTL
public actor CacheManager {
    public static let shared = CacheManager()

    private struct CacheEntry {
        let value: String
        let deadline: Date?
    }

    private var cache: [String: CacheEntry] = [:]
    private let maxSize = 500

    public init() {}

    // MARK: - Public API

    /// Store a value with optional TTL in milliseconds (0 = no expiry)
    public func put(_ key: String, value: String, ttl: Int64 = 0) {
        evictExpired()
        if cache.count >= maxSize {
            // Remove oldest entry
            if let oldest = cache.min(by: { ($0.value.deadline ?? .distantFuture) < ($1.value.deadline ?? .distantFuture) }) {
                cache.removeValue(forKey: oldest.key)
            }
        }
        let deadline: Date? = ttl > 0 ? Date().addingTimeInterval(Double(ttl) / 1000.0) : nil
        cache[key] = CacheEntry(value: value, deadline: deadline)
    }

    /// Get a cached value (returns nil if expired or not found)
    public func get(_ key: String) -> String? {
        guard let entry = cache[key] else { return nil }
        if let deadline = entry.deadline, Date() > deadline {
            cache.removeValue(forKey: key)
            return nil
        }
        return entry.value
    }

    /// Delete a cached value
    public func delete(_ key: String) {
        cache.removeValue(forKey: key)
    }

    /// Delete all entries matching a key prefix
    public func deletePrefix(_ prefix: String) {
        let keys = cache.keys.filter { $0.hasPrefix(prefix) }
        for key in keys { cache.removeValue(forKey: key) }
    }

    /// Clear all cache
    public func clear() {
        cache.removeAll()
    }

    // MARK: - Internal

    private func evictExpired() {
        let now = Date()
        let expired = cache.filter { entry in
            if let deadline = entry.value.deadline { return now > deadline }
            return false
        }
        for key in expired.keys {
            cache.removeValue(forKey: key)
        }
    }
}
