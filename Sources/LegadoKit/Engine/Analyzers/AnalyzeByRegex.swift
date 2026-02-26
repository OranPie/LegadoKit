import Foundation

/// Port of Legado's AnalyzeByRegex — regex based content extraction
public enum AnalyzeByRegex {

    /// Get first match as string
    public static func getString(_ content: String, rule: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: rule) else { return nil }
        let range = NSRange(content.startIndex..., in: content)
        guard let match = regex.firstMatch(in: content, range: range) else { return nil }
        if match.numberOfRanges > 1 {
            // Return first capture group
            if let r = Range(match.range(at: 1), in: content) {
                return String(content[r])
            }
        }
        if let r = Range(match.range, in: content) {
            return String(content[r])
        }
        return nil
    }

    /// Get all matches as string list
    public static func getStringList(_ content: String, rule: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: rule) else { return [] }
        let range = NSRange(content.startIndex..., in: content)
        let matches = regex.matches(in: content, range: range)
        var results: [String] = []
        for match in matches {
            if match.numberOfRanges > 1 {
                if let r = Range(match.range(at: 1), in: content) {
                    results.append(String(content[r]))
                }
            } else if let r = Range(match.range, in: content) {
                results.append(String(content[r]))
            }
        }
        return results
    }

    /// Get elements for %% parallel extraction
    /// regs[0] = container regex, regs[1..] = field patterns using $N capture groups
    public static func getElements(_ content: String, regs: [String], index: Int = 0) -> [[String]] {
        guard index < regs.count else { return [] }
        let pattern = regs[index]
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(content.startIndex..., in: content)
        let matches = regex.matches(in: content, range: range)

        if index == regs.count - 1 {
            // Last pattern: return all capture groups for each match
            var results: [[String]] = []
            for match in matches {
                var groups: [String] = []
                for g in 0..<match.numberOfRanges {
                    if let r = Range(match.range(at: g), in: content) {
                        groups.append(String(content[r]))
                    } else {
                        groups.append("")
                    }
                }
                results.append(groups)
            }
            return results
        } else {
            // Not last: concatenate all matches and recurse
            var combined = ""
            for match in matches {
                for g in 0..<match.numberOfRanges {
                    if let r = Range(match.range(at: g), in: content) {
                        combined += String(content[r])
                    }
                }
            }
            return getElements(combined, regs: regs, index: index + 1)
        }
    }

    /// Replace using regex with support for $N capture group references
    public static func replace(_ content: String, pattern: String, replacement: String, replaceFirst: Bool = false) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            // If regex is invalid, treat as literal replacement
            if replaceFirst {
                return content.replacingOccurrences(of: pattern, with: replacement)
            }
            return content.replacingOccurrences(of: pattern, with: replacement)
        }
        let range = NSRange(content.startIndex..., in: content)
        if replaceFirst {
            // Legado behavior: find first match, replace within that match, return only the result
            guard let match = regex.firstMatch(in: content, range: range) else { return "" }
            guard let matchR = Range(match.range, in: content) else { return "" }
            let matched = String(content[matchR])
            // Apply replacement on the matched substring
            let matchedRange = NSRange(matched.startIndex..., in: matched)
            return regex.stringByReplacingMatches(in: matched, range: matchedRange, withTemplate: replacement)
        } else {
            return regex.stringByReplacingMatches(in: content, range: range, withTemplate: replacement)
        }
    }
}
