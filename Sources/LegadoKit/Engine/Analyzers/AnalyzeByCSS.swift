import Foundation
import SwiftSoup

/// Port of Legado's AnalyzeByJSoup — CSS selector based content extraction
public final class AnalyzeByCSS {
    private let element: Element

    public init(_ content: Any) throws {
        if let el = content as? Element {
            self.element = el
        } else if let doc = content as? Document {
            self.element = doc
        } else {
            let str = content as? String ?? String(describing: content)
            self.element = try SwiftSoup.parse(str)
        }
    }

    // MARK: - getString

    public func getString(_ ruleStr: String) -> String {
        let list = getStringList(ruleStr)
        return list.joined(separator: "\n")
    }

    public func getString0(_ ruleStr: String) -> String {
        let list = getStringList(ruleStr)
        return list.first ?? ""
    }

    // MARK: - getStringList

    public func getStringList(_ ruleStr: String) -> [String] {
        let analyzer = RuleAnalyzer(ruleStr)
        let rules = analyzer.splitRule("&&", "||", "%%")
        if rules.count == 1 {
            return getResultList(ruleStr)
        }
        let elementsType = analyzer.elementsType
        var results: [String] = []
        for r in rules {
            let list = getResultList(r)
            if elementsType == "||" && !list.isEmpty {
                return list
            }
            results.append(contentsOf: list)
        }
        return results
    }

    // MARK: - getElements

    public func getElements(_ ruleStr: String) -> [Element] {
        let analyzer = RuleAnalyzer(ruleStr)
        let rules = analyzer.splitRule("&&", "||", "%%")
        if rules.count == 1 {
            return getElementsSingle(ruleStr)
        }
        let elementsType = analyzer.elementsType
        var results: [Element] = []
        if elementsType == "%%" {
            // Interleave
            let lists = rules.map { getElementsSingle($0) }
            let maxLen = lists.map(\.count).max() ?? 0
            for i in 0..<maxLen {
                for list in lists {
                    if i < list.count { results.append(list[i]) }
                }
            }
        } else {
            for r in rules {
                let list = getElementsSingle(r)
                if elementsType == "||" && !list.isEmpty { return list }
                results.append(contentsOf: list)
            }
        }
        return results
    }

    // MARK: - Internal

    private func getResultList(_ ruleStr: String) -> [String] {
        // Split by @ to chain selectors, last segment is the attribute
        let parts = splitSelectorAndAttr(ruleStr)
        let selectorParts = parts.selectors
        let lastRule = parts.attr

        var elements = Elements([element])
        for sel in selectorParts {
            let trimmed = sel.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            var newElements = Elements()
            for el in elements.array() {
                if let selected = try? el.select(trimmed) {
                    for s in selected.array() { newElements.add(s) }
                }
            }
            elements = newElements
        }
        return extractAttr(from: elements, attr: lastRule)
    }

    private func getElementsSingle(_ ruleStr: String) -> [Element] {
        // Handle index suffix: rule!N or rule.N
        let (selector, index) = parseIndex(ruleStr)
        guard !selector.isEmpty else { return [element] }

        var results: [Element] = []
        if let selected = try? element.select(selector) {
            results = selected.array()
        }

        if let idx = index {
            let i = idx < 0 ? results.count + idx : idx
            if i >= 0 && i < results.count {
                return [results[i]]
            }
            return []
        }
        return results
    }

    // MARK: - Attribute Extraction

    private func extractAttr(from elements: Elements, attr: String) -> [String] {
        var results: [String] = []
        for el in elements.array() {
            let value: String
            switch attr.lowercased() {
            case "text", "":
                value = (try? el.text()) ?? ""
            case "textnodes":
                value = el.textNodes().map { $0.text() }.joined(separator: "")
            case "owntext":
                value = (try? el.ownText()) ?? ""
            case "html":
                value = (try? el.html()) ?? ""
            case "outerhtml", "all":
                value = (try? el.outerHtml()) ?? ""
            case "tag":
                value = el.tagName()
            default:
                value = (try? el.attr(attr)) ?? ""
            }
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { results.append(trimmed) }
        }
        return results
    }

    /// Split `selector@attr` — the last `@` separates selector from attribute
    private func splitSelectorAndAttr(_ rule: String) -> (selectors: [String], attr: String) {
        let parts = rule.components(separatedBy: "@")
        if parts.count <= 1 {
            return (selectors: [rule], attr: "text")
        }
        let attr = parts.last!
        let selectorStr = parts.dropLast().joined(separator: "@")
        let selectors = selectorStr.isEmpty ? [] : [selectorStr]
        return (selectors: selectors, attr: attr)
    }

    /// Parse `selector!N` or `selector.-1` index suffix
    private func parseIndex(_ rule: String) -> (selector: String, index: Int?) {
        // Check for !N suffix
        if let bangIdx = rule.lastIndex(of: "!") {
            let afterBang = String(rule[rule.index(after: bangIdx)...])
            if let n = Int(afterBang) {
                return (String(rule[..<bangIdx]), n)
            }
        }
        return (rule, nil)
    }
}
