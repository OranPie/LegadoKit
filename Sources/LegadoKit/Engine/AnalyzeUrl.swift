import Foundation

/// Port of Legado's AnalyzeUrl — builds HTTP requests from URL rule strings
/// with variable substitution, JS execution, and option parsing.
public final class AnalyzeUrl {

    // MARK: - Properties

    public var ruleUrl: String = ""
    public var url: String = ""
    public var body: String?
    public var method: String = "GET"
    public var headerMap: [String: String] = [:]
    public var charset: String?
    public var retry: Int = 0
    public var type: String?
    public var useWebView: Bool = false
    public var webJs: String?

    private var baseUrl: String
    private var source: (any BaseSourceProtocol)?
    private var ruleData: (any RuleDataProtocol)?
    private var page: Int?
    private var key: String?
    private var jsEngine: JSEngine?

    // Patterns
    private static let pagePattern = try! NSRegularExpression(pattern: "<(.*?)>")
    private static let jsPattern = try! NSRegularExpression(
        pattern: "<js>([\\s\\S]*?)</js>|@js:([\\s\\S]*)",
        options: .caseInsensitive
    )
    private static let evalPattern = try! NSRegularExpression(pattern: "\\{\\{([\\s\\S]*?)\\}\\}")

    // MARK: - Init

    public init(
        ruleUrl: String,
        key: String? = nil,
        page: Int? = nil,
        headerMapF: [String: String]? = nil,
        baseUrl: String? = nil,
        source: (any BaseSourceProtocol)? = nil,
        ruleData: (any RuleDataProtocol)? = nil
    ) {
        self.ruleUrl = ruleUrl
        self.baseUrl = baseUrl ?? ""
        self.source = source
        self.ruleData = ruleData
        self.page = page
        self.key = key

        // Get headers from source
        if let headerMapF = headerMapF {
            self.headerMap = headerMapF
        } else if let source = source {
            self.headerMap = source.getHeaderMap()
        }

        initUrl()
    }

    // MARK: - Init URL (3 phases)

    private func initUrl() {
        var urlStr = ruleUrl

        // Phase 1: Execute JS blocks in URL
        urlStr = analyzeJs(urlStr)

        // Phase 2: Replace {{}} and <page> patterns
        urlStr = replaceKeyPageJs(urlStr)

        // Phase 3: Parse URL and options
        analyzeUrl(urlStr)
    }

    /// Phase 1: Execute @js: and <js>...</js> blocks
    private func analyzeJs(_ ruleUrl: String) -> String {
        var result = ruleUrl
        let nsStr = ruleUrl as NSString
        let range = NSRange(location: 0, length: nsStr.length)
        let matches = Self.jsPattern.matches(in: ruleUrl, range: range)

        guard !matches.isEmpty else { return result }

        var start = 0
        var accumulated = ""

        for match in matches {
            if match.range.location > start {
                let before = nsStr.substring(with: NSRange(location: start, length: match.range.location - start))
                accumulated += before.replacingOccurrences(of: "@result", with: accumulated)
            }
            let jsContent: String
            if match.range(at: 2).location != NSNotFound {
                jsContent = nsStr.substring(with: match.range(at: 2))
            } else {
                jsContent = nsStr.substring(with: match.range(at: 1))
            }
            if let jsResult = evalJS(jsContent, result: accumulated) {
                accumulated = String(describing: jsResult)
            }
            start = match.range.location + match.range.length
        }

        if nsStr.length > start {
            let remaining = nsStr.substring(from: start)
            accumulated += remaining.replacingOccurrences(of: "@result", with: accumulated)
        }

        return accumulated.isEmpty ? ruleUrl : accumulated
    }

    /// Phase 2: Replace {{expression}} and <item1,item2> page patterns
    private func replaceKeyPageJs(_ urlStr: String) -> String {
        var result = urlStr

        // Replace {{expression}} with JS evaluation results
        let nsStr = result as NSString
        let range = NSRange(location: 0, length: nsStr.length)
        let evalMatches = Self.evalPattern.matches(in: result, range: range)

        if !evalMatches.isEmpty {
            let mutable = NSMutableString(string: result)
            for match in evalMatches.reversed() {
                let exprRange = match.range(at: 1)
                let expr = nsStr.substring(with: exprRange)
                var replacement = ""
                if let jsResult = evalJS(expr, result: result) {
                    if let d = jsResult as? Double, d == d.rounded(.towardZero) {
                        replacement = String(Int(d))
                    } else {
                        replacement = String(describing: jsResult)
                    }
                }
                mutable.replaceCharacters(in: match.range, with: replacement)
            }
            result = mutable as String
        }

        // Replace <item1,item2,item3> with page-indexed selection
        let nsResult = result as NSString
        let pageRange = NSRange(location: 0, length: nsResult.length)
        let pageMatches = Self.pagePattern.matches(in: result, range: pageRange)

        if !pageMatches.isEmpty {
            let mutable = NSMutableString(string: result)
            for match in pageMatches.reversed() {
                let innerRange = match.range(at: 1)
                let inner = nsResult.substring(with: innerRange)
                let items = inner.components(separatedBy: ",")
                let pageIndex = (page ?? 1) - 1
                let selected: String
                if pageIndex < items.count {
                    selected = items[pageIndex]
                } else {
                    selected = items.last ?? ""
                }
                mutable.replaceCharacters(in: match.range, with: selected)
            }
            result = mutable as String
        }

        return result
    }

    /// Phase 3: Parse URL and JSON options
    private func analyzeUrl(_ urlStr: String) {
        var urlPart = urlStr
        var optionStr: String?

        // Split at first `,{` to separate URL from options
        if let commaIdx = urlStr.range(of: ",{") {
            urlPart = String(urlStr[..<commaIdx.lowerBound])
            optionStr = String(urlStr[commaIdx.lowerBound...].dropFirst()) // drop the comma
        }

        // Resolve to absolute URL
        if !urlPart.hasPrefix("http://") && !urlPart.hasPrefix("https://") && !urlPart.hasPrefix("data:") {
            if let base = URL(string: baseUrl), let resolved = URL(string: urlPart, relativeTo: base) {
                urlPart = resolved.absoluteString
            }
        }

        self.url = urlPart

        // Parse JSON options
        guard let optionStr = optionStr,
              let optionData = optionStr.data(using: .utf8),
              let options = try? JSONSerialization.jsonObject(with: optionData) as? [String: Any]
        else { return }

        if let m = options["method"] as? String {
            self.method = m.uppercased()
        }
        if let c = options["charset"] as? String {
            self.charset = c
        }
        if let h = options["headers"] as? [String: String] {
            self.headerMap.merge(h) { _, new in new }
        } else if let h = options["headers"] as? String,
                  let hData = h.data(using: .utf8),
                  let hMap = try? JSONSerialization.jsonObject(with: hData) as? [String: String] {
            self.headerMap.merge(hMap) { _, new in new }
        }
        if let b = options["body"] as? String {
            self.body = b
            if self.method == "GET" { self.method = "POST" }
        } else if let b = options["body"] {
            if let data = try? JSONSerialization.data(withJSONObject: b),
               let str = String(data: data, encoding: .utf8) {
                self.body = str
                if self.method == "GET" { self.method = "POST" }
            }
        }
        if let r = options["retry"] as? Int {
            self.retry = r
        }
        if let t = options["type"] as? String {
            self.type = t
        }
        if let wv = options["webView"] {
            if let b = wv as? Bool { self.useWebView = b }
            else { self.useWebView = true }
        }
        if let wj = options["webJs"] as? String {
            self.webJs = wj
        }
        if let js = options["js"] as? String {
            // Evaluate JS for final URL modification
            if let jsResult = evalJS(js, result: url) {
                self.url = String(describing: jsResult)
            }
        }
    }

    // MARK: - Execute Request

    public func getStrResponse(httpClient: HTTPClientProtocol = URLSessionHTTPClient.shared) async throws -> StrResponse {
        var response: StrResponse
        var lastError: Error?

        for attempt in 0...retry {
            do {
                if method == "POST" {
                    let contentType: String?
                    if let body = body {
                        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
                        if trimmed.hasPrefix("{") || trimmed.hasPrefix("[") {
                            contentType = "application/json; charset=utf-8"
                        } else if trimmed.hasPrefix("<?xml") {
                            contentType = "application/xml; charset=utf-8"
                        } else {
                            contentType = "application/x-www-form-urlencoded"
                        }
                    } else {
                        contentType = nil
                    }
                    response = try await httpClient.post(url: url, headers: headerMap,
                                                         body: body, contentType: contentType)
                } else {
                    response = try await httpClient.get(url: url, headers: headerMap)
                }
                return response
            } catch {
                lastError = error
                if attempt < retry {
                    try await Task.sleep(nanoseconds: 500_000_000) // 0.5s between retries
                }
            }
        }
        throw lastError ?? LegadoError.networkError(underlying: URLError(.unknown))
    }

    // MARK: - JS Evaluation

    private func evalJS(_ jsStr: String, result: Any?) -> Any? {
        let engine = getJSEngine()
        let bindings: [String: Any?] = [
            "baseUrl": baseUrl,
            "page": page,
            "key": key,
            "result": result,
        ]
        return try? engine.evaluate(jsStr, bindings: bindings)
    }

    private func getJSEngine() -> JSEngine {
        if let engine = jsEngine { return engine }
        let engine = JSEngine()
        jsEngine = engine
        return engine
    }
}
