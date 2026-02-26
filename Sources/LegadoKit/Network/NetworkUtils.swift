import Foundation

/// Port of Legado's NetworkUtils — URL manipulation utilities
public enum NetworkUtils {

    /// Get absolute URL from a relative URL and base
    /// Matches Legado's NetworkUtils.getAbsoluteURL()
    public static func getAbsoluteURL(baseURL: URL?, relative: String) -> String {
        let trimmed = relative.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }

        // Already absolute
        if trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") || trimmed.hasPrefix("data:") {
            return trimmed
        }

        // Protocol-relative
        if trimmed.hasPrefix("//") {
            let scheme = baseURL?.scheme ?? "https"
            return "\(scheme):\(trimmed)"
        }

        guard let base = baseURL else { return trimmed }

        if let resolved = URL(string: trimmed, relativeTo: base) {
            return resolved.absoluteString
        }
        return trimmed
    }

    /// Overload accepting string base URL
    public static func getAbsoluteURL(base: String?, relative: String) -> String {
        let baseURL = base.flatMap { URL(string: $0) }
        return getAbsoluteURL(baseURL: baseURL, relative: relative)
    }

    /// Get the base URL (scheme + host + port)
    public static func getBaseUrl(_ urlStr: String) -> String? {
        guard let url = URL(string: urlStr) else { return nil }
        var base = ""
        if let scheme = url.scheme { base += scheme + "://" }
        if let host = url.host { base += host }
        if let port = url.port, port != 80, port != 443 {
            base += ":\(port)"
        }
        return base.isEmpty ? nil : base
    }

    /// Get host from URL string
    public static func getHost(_ urlStr: String) -> String? {
        return URL(string: urlStr)?.host
    }

    /// Get subdomain from URL
    /// e.g., "https://m.example.com/path" → "m.example.com"
    public static func getSubDomain(_ urlStr: String) -> String {
        guard let host = getHost(urlStr) else { return urlStr }
        return host
    }

    /// Check if a string is a valid URL
    public static func isUrl(_ str: String) -> Bool {
        let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://")
            || trimmed.hasPrefix("//") || trimmed.hasPrefix("data:")
    }

    /// Check if a string is a data URL
    public static func isDataUrl(_ str: String) -> Bool {
        return str.hasPrefix("data:")
    }

    /// Check if content is JSON
    public static func isJson(_ str: String) -> Bool {
        let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.hasPrefix("{") || trimmed.hasPrefix("[")
    }

    /// Encode URL component
    public static func encode(_ str: String) -> String {
        return str.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? str
    }

    /// Decode URL component
    public static func decode(_ str: String) -> String {
        return str.removingPercentEncoding ?? str
    }
}
