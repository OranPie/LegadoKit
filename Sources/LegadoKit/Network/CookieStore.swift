import Foundation

/// Port of Legado's CookieStore — domain-scoped cookie storage
public actor CookieStore {
    public static let shared = CookieStore()

    /// domain → cookie string ("key=value; key2=value2")
    private var cookieMap: [String: String] = [:]

    public init() {}

    // MARK: - Public API

    public func setCookie(url: String, cookie: String) {
        let domain = getKeyFromUrl(url)
        guard !domain.isEmpty else { return }
        cookieMap[domain] = cookie
    }

    public func replaceCookie(url: String, cookie: String) {
        let domain = getKeyFromUrl(url)
        guard !domain.isEmpty else { return }
        var existing = parseCookies(cookieMap[domain] ?? "")
        let new = parseCookies(cookie)
        existing.merge(new) { _, new in new }
        cookieMap[domain] = formatCookies(existing)
    }

    public func getCookie(url: String) -> String {
        let domain = getKeyFromUrl(url)
        return cookieMap[domain] ?? ""
    }

    public func getKey(url: String, key: String) -> String? {
        let cookies = parseCookies(getCookie(url: url))
        return cookies[key]
    }

    public func removeCookie(url: String) {
        let domain = getKeyFromUrl(url)
        cookieMap.removeValue(forKey: domain)
    }

    public func clear() {
        cookieMap.removeAll()
    }

    // MARK: - Helpers

    /// Extract domain key from URL — matches Legado's getKey()
    private func getKeyFromUrl(_ url: String) -> String {
        guard let parsed = URL(string: url), let host = parsed.host else {
            // If not a valid URL, use as-is (might be a domain string)
            return url.lowercased()
        }
        return host.lowercased()
    }

    /// Parse "key=value; key2=value2" into dictionary
    private func parseCookies(_ cookieStr: String) -> [String: String] {
        var result: [String: String] = [:]
        let pairs = cookieStr.components(separatedBy: ";")
        for pair in pairs {
            let trimmed = pair.trimmingCharacters(in: .whitespaces)
            guard let eqIdx = trimmed.firstIndex(of: "=") else { continue }
            let key = String(trimmed[..<eqIdx]).trimmingCharacters(in: .whitespaces)
            let value = String(trimmed[trimmed.index(after: eqIdx)...]).trimmingCharacters(in: .whitespaces)
            if !key.isEmpty {
                result[key] = value
            }
        }
        return result
    }

    /// Format dictionary back to cookie string
    private func formatCookies(_ cookies: [String: String]) -> String {
        return cookies.map { "\($0.key)=\($0.value)" }.joined(separator: "; ")
    }
}
