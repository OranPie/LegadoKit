import Foundation
import Sextant

/// Port of Legado's AnalyzeByJSonPath — JSONPath based content extraction via Sextant
public final class AnalyzeByJSONPath {
    private let json: Any

    public init(_ content: Any) throws {
        if let str = content as? String {
            let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("{") || trimmed.hasPrefix("[") {
                if let data = trimmed.data(using: .utf8),
                   let parsed = try? JSONSerialization.jsonObject(with: data) {
                    self.json = parsed
                } else {
                    self.json = str
                }
            } else {
                self.json = str
            }
        } else {
            self.json = content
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

    // MARK: - getObject

    public func getObject(_ ruleStr: String) -> Any? {
        return queryPath(ruleStr)
    }

    // MARK: - getList

    public func getList(_ ruleStr: String) -> [Any] {
        let analyzer = RuleAnalyzer(ruleStr)
        let rules = analyzer.splitRule("&&", "||", "%%")
        if rules.count == 1 {
            return getListSingle(ruleStr)
        }
        let elementsType = analyzer.elementsType
        var results: [Any] = []
        if elementsType == "%%" {
            let lists = rules.map { getListSingle($0) }
            let maxLen = lists.map(\.count).max() ?? 0
            for i in 0..<maxLen {
                for list in lists {
                    if i < list.count { results.append(list[i]) }
                }
            }
        } else {
            for r in rules {
                let list = getListSingle(r)
                if elementsType == "||" && !list.isEmpty { return list }
                results.append(contentsOf: list)
            }
        }
        return results
    }

    // MARK: - Internal

    private func getResultList(_ path: String) -> [String] {
        guard let result = queryPath(path) else { return [] }
        return toStringList(result)
    }

    private func getListSingle(_ path: String) -> [Any] {
        guard let result = queryPath(path) else { return [] }
        if let arr = result as? [Any] { return arr }
        return [result]
    }

    private func queryPath(_ path: String) -> Any? {
        // Use Sextant JSONPath query
        guard let data = toJsonData(json) else { return nil }
        if let results: [Any] = data.query(values: path) {
            if results.count == 1 { return results[0] }
            if results.isEmpty { return nil }
            return results
        }
        return nil
    }

    private func toJsonData(_ obj: Any) -> Data? {
        if let data = obj as? Data { return data }
        if let str = obj as? String { return str.data(using: .utf8) }
        return try? JSONSerialization.data(withJSONObject: obj)
    }

    private func toStringList(_ value: Any) -> [String] {
        if let arr = value as? [Any] {
            return arr.compactMap { item in
                if let s = item as? String { return s }
                if let n = item as? NSNumber { return n.stringValue }
                if let data = try? JSONSerialization.data(withJSONObject: item),
                   let s = String(data: data, encoding: .utf8) { return s }
                return nil
            }
        }
        if let s = value as? String { return [s] }
        if let n = value as? NSNumber { return [n.stringValue] }
        return []
    }
}
