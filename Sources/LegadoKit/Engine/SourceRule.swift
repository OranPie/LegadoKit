import Foundation

/// Port of Legado's RuleMode enum — determines which analyzer to use
public enum RuleMode: Sendable {
    case css       // SwiftSoup CSS selectors (default for HTML)
    case xPath     // XPath via Fuzi
    case json      // JSONPath via Sextant
    case js        // JavaScript via QuickJS
    case regex     // Foundation Regex
}

/// Parsed representation of a single rule segment
public struct SourceRule: Sendable {
    public var mode: RuleMode
    public var rule: String
    public var replaceRegex: String = ""
    public var replacement: String = ""
    public var replaceFirst: Bool = false
    public var putMap: [String: String] = [:]
    public var ruleParam: [String] = []
    public var ruleType: [Int] = []  // -2 = @get, -1 = {{}}, 0 = literal, >0 = $N

    public static let getRuleType = -2
    public static let jsRuleType = -1

    public init(rule: String, mode: RuleMode = .css) {
        self.rule = rule
        self.mode = mode
    }
}
