import Foundation

/// Port of Legado's RuleAnalyzer — splits rule strings by delimiters
/// while respecting balanced brackets, quotes, and nested selectors.
public final class RuleAnalyzer {
    public let queue: String
    private let chars: [Character]
    public private(set) var pos: Int = 0
    public private(set) var start: Int = 0
    private var startX: Int = 0
    public private(set) var rule: [String] = []
    public private(set) var step: Int = 0
    public var elementsType: String = ""

    public init(_ ruleStr: String) {
        self.queue = ruleStr
        self.chars = Array(ruleStr)
    }

    /// Remaining length
    public var remaining: Int { chars.count - pos }

    /// Whether we've consumed everything
    public var isEmpty: Bool { pos >= chars.count }

    // MARK: - Trim

    /// Skip leading `@` or whitespace
    public func trim() {
        var p = pos
        while p < chars.count {
            let c = chars[p]
            if c == "@" || c.asciiValue.map({ $0 < 33 }) == true {
                p += 1
            } else {
                break
            }
        }
        pos = p
        start = p
    }

    // MARK: - Consume

    /// Advance pos to the position of `seq`, return true if found
    @discardableResult
    public func consumeTo(_ seq: String) -> Bool {
        let seqChars = Array(seq)
        let seqLen = seqChars.count
        guard seqLen > 0 else { return false }
        let end = chars.count - seqLen
        var i = pos
        while i <= end {
            if matchAt(i, seqChars) {
                pos = i
                return true
            }
            i += 1
        }
        pos = chars.count
        return false
    }

    /// Advance pos to the position of any of the given sequences
    @discardableResult
    public func consumeToAny(_ seqs: [String]) -> Bool {
        let seqArrays = seqs.map { Array($0) }
        var i = pos
        while i < chars.count {
            for seq in seqArrays {
                if i + seq.count <= chars.count && matchAt(i, seq) {
                    pos = i
                    step = seq.count
                    return true
                }
            }
            i += 1
        }
        pos = chars.count
        return false
    }

    // MARK: - Chomp Balanced

    /// Extract balanced content between open/close chars, handling escapes and quotes
    @discardableResult
    public func chompCodeBalanced(open: Character, close: Character) -> Bool {
        var depth = 0
        var bracketDepth = 0
        var i = pos
        guard i < chars.count && chars[i] == open else { return false }
        i += 1
        depth += 1
        while i < chars.count && depth > 0 {
            let c = chars[i]
            if c == "\\" {
                i += 2 // skip escaped char
                continue
            }
            if c == "'" || c == "\"" {
                // skip quoted string
                let quote = c
                i += 1
                while i < chars.count && chars[i] != quote {
                    if chars[i] == "\\" { i += 1 }
                    i += 1
                }
                i += 1
                continue
            }
            if c == "[" { bracketDepth += 1 }
            else if c == "]" { bracketDepth -= 1 }
            else if c == open { depth += 1 }
            else if c == close { depth -= 1 }
            i += 1
        }
        pos = i
        return depth == 0
    }

    /// Simpler balanced extraction for CSS/XPath (no escape handling)
    @discardableResult
    public func chompRuleBalanced(open: Character, close: Character) -> Bool {
        var depth = 0
        var i = pos
        guard i < chars.count && chars[i] == open else { return false }
        i += 1
        depth += 1
        while i < chars.count && depth > 0 {
            let c = chars[i]
            if c == "'" || c == "\"" {
                let quote = c
                i += 1
                while i < chars.count && chars[i] != quote { i += 1 }
                i += 1
                continue
            }
            if c == open { depth += 1 }
            else if c == close { depth -= 1 }
            i += 1
        }
        pos = i
        return depth == 0
    }

    // MARK: - Split Rule

    /// Split rule string by one or more delimiters
    /// Returns array of rule segments, sets `elementsType` to the delimiter found
    public func splitRule(_ splits: String...) -> [String] {
        return splitRule(splits)
    }

    public func splitRule(_ splits: [String]) -> [String] {
        if splits.count == 1 {
            return splitRuleSingle(splits[0])
        }
        var result: [String] = []
        let splitArrays = splits.map { Array($0) }
        startX = pos
        while pos < chars.count {
            // Skip balanced brackets
            let c = chars[pos]
            if c == "[" {
                chompRuleBalanced(open: "[", close: "]")
                continue
            }
            if c == "(" {
                chompRuleBalanced(open: "(", close: ")")
                continue
            }
            // Check for any delimiter
            var found = false
            for seq in splitArrays {
                if pos + seq.count <= chars.count && matchAt(pos, seq) {
                    let segment = String(chars[startX..<pos])
                    result.append(segment)
                    pos += seq.count
                    startX = pos
                    elementsType = String(seq)
                    found = true
                    break
                }
            }
            if !found { pos += 1 }
        }
        // Remaining
        if startX < chars.count {
            result.append(String(chars[startX..<chars.count]))
        }
        pos = start // reset
        return result
    }

    private func splitRuleSingle(_ split: String) -> [String] {
        let splitChars = Array(split)
        var result: [String] = []
        startX = pos
        while pos < chars.count {
            let c = chars[pos]
            if c == "[" {
                chompRuleBalanced(open: "[", close: "]")
                continue
            }
            if c == "(" {
                chompRuleBalanced(open: "(", close: ")")
                continue
            }
            if pos + splitChars.count <= chars.count && matchAt(pos, splitChars) {
                result.append(String(chars[startX..<pos]))
                pos += splitChars.count
                startX = pos
                elementsType = split
                continue
            }
            pos += 1
        }
        if startX < chars.count {
            result.append(String(chars[startX..<chars.count]))
        }
        pos = start
        return result
    }

    // MARK: - Inner Rule

    /// Find and transform inner rule patterns like `{$.xxx}`
    public func innerRule(_ inner: String, transform: (String) -> String?) -> String {
        let innerChars = Array(inner)
        var result = ""
        var lastEnd = 0
        pos = 0
        while pos < chars.count {
            if pos + innerChars.count <= chars.count && matchAt(pos, innerChars) {
                result += String(chars[lastEnd..<pos])
                pos += innerChars.count - 1 // position at the `{`
                let ruleStart = pos + 1
                if chompCodeBalanced(open: "{", close: "}") {
                    let innerContent = String(chars[ruleStart..<(pos - 1)])
                    if let transformed = transform(inner.dropLast().appending(innerContent)) {
                        result += transformed
                    }
                    lastEnd = pos
                } else {
                    result += String(innerChars)
                    lastEnd = pos
                }
            } else {
                pos += 1
            }
        }
        if lastEnd < chars.count {
            result += String(chars[lastEnd..<chars.count])
        }
        return result
    }

    // MARK: - Helpers

    private func matchAt(_ index: Int, _ seq: [Character]) -> Bool {
        guard index + seq.count <= chars.count else { return false }
        for j in 0..<seq.count {
            if chars[index + j] != seq[j] { return false }
        }
        return true
    }
}
