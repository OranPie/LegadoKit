import Foundation
import Fuzi

/// Port of Legado's AnalyzeByXPath — XPath based content extraction via Fuzi/libxml2
public final class AnalyzeByXPath {
    private let document: Fuzi.HTMLDocument

    public init(_ content: Any) throws {
        if let doc = content as? Fuzi.HTMLDocument {
            self.document = doc
        } else if let el = content as? Fuzi.XMLElement {
            // Wrap element in a document
            let html = el.rawXML
            self.document = try Fuzi.HTMLDocument(string: html)
        } else {
            var str = content as? String ?? String(describing: content)
            // Auto-wrap incomplete HTML fragments
            let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("<?xml") || trimmed.hasPrefix("<xml") {
                self.document = try Fuzi.HTMLDocument(string: str)
            } else {
                if trimmed.hasSuffix("</td>") {
                    str = "<tr>\(str)</tr>"
                }
                if trimmed.hasSuffix("</tr>") || trimmed.hasSuffix("</tbody>") {
                    str = "<table>\(str)</table>"
                }
                self.document = try Fuzi.HTMLDocument(string: str)
            }
        }
    }

    // MARK: - getString

    public func getString(_ ruleStr: String) -> String {
        let list = getStringList(ruleStr)
        return list.joined(separator: "\n")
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
            if elementsType == "||" && !list.isEmpty { return list }
            results.append(contentsOf: list)
        }
        return results
    }

    // MARK: - getElements

    public func getElements(_ ruleStr: String) -> [Fuzi.XMLElement] {
        let analyzer = RuleAnalyzer(ruleStr)
        let rules = analyzer.splitRule("&&", "||", "%%")
        if rules.count == 1 {
            return getElementsSingle(ruleStr)
        }
        let elementsType = analyzer.elementsType
        var results: [Fuzi.XMLElement] = []
        if elementsType == "%%" {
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

    private func getResultList(_ xpath: String) -> [String] {
        guard let root = document.root else { return [] }
        let nodes = root.xpath(xpath)
        var results: [String] = []
        for node in nodes {
            if let text = node.stringValue.nilIfEmpty {
                results.append(text)
            }
        }
        return results
    }

    private func getElementsSingle(_ xpath: String) -> [Fuzi.XMLElement] {
        guard let root = document.root else { return [] }
        let nodes = root.xpath(xpath)
        return nodes.compactMap { $0 as? Fuzi.XMLElement }
    }
}

private extension String {
    var nilIfEmpty: String? {
        let trimmed = self.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
