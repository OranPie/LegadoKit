import Foundation

/// Port of Legado's Rss — orchestrates RSS article listing and content fetching.
public actor RssEngine {
    private let httpClient: HTTPClientProtocol

    public init(httpClient: HTTPClientProtocol = URLSessionHTTPClient.shared) {
        self.httpClient = httpClient
    }

    // MARK: - Get Articles

    public func getArticles(source: RssSource, sortUrl: String? = nil, page: Int = 1) async throws -> (articles: [RssArticle], nextPageUrl: String?) {
        let url = sortUrl ?? source.sourceUrl
        guard !url.isEmpty else { return ([], nil) }

        let analyzeUrl = AnalyzeUrl(
            ruleUrl: url,
            page: page,
            source: source
        )
        let response = try await analyzeUrl.getStrResponse(httpClient: httpClient)
        guard !response.body.isEmpty else { return ([], nil) }

        // If no custom rules, try standard RSS/Atom parsing
        if source.ruleArticles == nil || source.ruleArticles?.isEmpty == true {
            return parseStandardRss(response.body, source: source)
        }

        return parseByRule(response, source: source)
    }

    // MARK: - Get Content

    public func getContent(source: RssSource, article: RssArticle) async throws -> String {
        guard let ruleContent = source.ruleContent, !ruleContent.isEmpty else {
            return article.content ?? article.description ?? ""
        }

        let analyzeUrl = AnalyzeUrl(
            ruleUrl: article.link,
            source: source
        )
        let response = try await analyzeUrl.getStrResponse(httpClient: httpClient)
        guard !response.body.isEmpty else {
            throw LegadoError.emptyContent(url: article.link)
        }

        let analyzeRule = AnalyzeRule(source: source)
        analyzeRule.setContent(response.body, baseUrl: response.url)
        return analyzeRule.getString(ruleContent)
    }

    // MARK: - Standard RSS/Atom Parsing

    private func parseStandardRss(_ body: String, source: RssSource) -> (articles: [RssArticle], nextPageUrl: String?) {
        // Simple XML-based RSS parsing using regex (lightweight, no XML parser dependency)
        var articles: [RssArticle] = []
        let itemPattern = try! NSRegularExpression(pattern: "<item[^>]*>([\\s\\S]*?)</item>", options: .caseInsensitive)
        let entryPattern = try! NSRegularExpression(pattern: "<entry[^>]*>([\\s\\S]*?)</entry>", options: .caseInsensitive)

        let nsBody = body as NSString
        let range = NSRange(location: 0, length: nsBody.length)

        // Try RSS <item> first, then Atom <entry>
        var matches = itemPattern.matches(in: body, range: range)
        if matches.isEmpty {
            matches = entryPattern.matches(in: body, range: range)
        }

        for (index, match) in matches.enumerated() {
            let itemContent = nsBody.substring(with: match.range(at: 1))
            var article = RssArticle()
            article.origin = source.sourceUrl
            article.order = Int64(index)
            article.title = extractTag(itemContent, tag: "title") ?? ""
            article.link = extractTag(itemContent, tag: "link")
                ?? extractAttr(itemContent, tag: "link", attr: "href") ?? ""
            article.pubDate = extractTag(itemContent, tag: "pubDate")
                ?? extractTag(itemContent, tag: "published")
                ?? extractTag(itemContent, tag: "updated")
            article.description = extractTag(itemContent, tag: "description")
                ?? extractTag(itemContent, tag: "summary")
                ?? extractTag(itemContent, tag: "content")
            article.image = extractImageUrl(itemContent)
            if !article.title.isEmpty {
                articles.append(article)
            }
        }
        return (articles, nil)
    }

    // MARK: - Custom Rule Parsing

    private func parseByRule(_ response: StrResponse, source: RssSource) -> (articles: [RssArticle], nextPageUrl: String?) {
        let analyzeRule = AnalyzeRule(source: source)
        analyzeRule.setContent(response.body, baseUrl: response.url)

        guard let ruleArticles = source.ruleArticles, !ruleArticles.isEmpty else {
            return ([], nil)
        }

        let elements = analyzeRule.getElements(ruleArticles)
        var articles: [RssArticle] = []

        for (index, element) in elements.enumerated() {
            analyzeRule.setContent(element)
            var article = RssArticle()
            article.origin = source.sourceUrl
            article.order = Int64(index)
            article.title = analyzeRule.getString(source.ruleTitle)
            article.link = analyzeRule.getString(source.ruleLink, isUrl: true)
            article.pubDate = analyzeRule.getString(source.rulePubDate)
            article.description = analyzeRule.getString(source.ruleDescription)
            article.image = analyzeRule.getString(source.ruleImage, isUrl: true)
            if !article.title.isEmpty {
                articles.append(article)
            }
        }

        // Next page
        var nextPageUrl: String?
        if let nextRule = source.ruleNextPage, !nextRule.isEmpty {
            analyzeRule.setContent(response.body, baseUrl: response.url)
            let next = analyzeRule.getString(nextRule, isUrl: true)
            if !next.isEmpty { nextPageUrl = next }
        }

        return (articles, nextPageUrl)
    }

    // MARK: - XML Helpers

    private func extractTag(_ content: String, tag: String) -> String? {
        let pattern = "<\(tag)[^>]*><!\\[CDATA\\[([\\s\\S]*?)\\]\\]></\(tag)>|<\(tag)[^>]*>([\\s\\S]*?)</\(tag)>"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return nil }
        let nsContent = content as NSString
        let range = NSRange(location: 0, length: nsContent.length)
        guard let match = regex.firstMatch(in: content, range: range) else { return nil }
        // CDATA group
        if match.range(at: 1).location != NSNotFound {
            return nsContent.substring(with: match.range(at: 1))
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        // Regular group
        if match.range(at: 2).location != NSNotFound {
            return nsContent.substring(with: match.range(at: 2))
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return nil
    }

    private func extractAttr(_ content: String, tag: String, attr: String) -> String? {
        let pattern = "<\(tag)[^>]*\(attr)=[\"']([^\"']*)[\"'][^>]*/>"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return nil }
        let nsContent = content as NSString
        let range = NSRange(location: 0, length: nsContent.length)
        guard let match = regex.firstMatch(in: content, range: range),
              match.range(at: 1).location != NSNotFound else { return nil }
        return nsContent.substring(with: match.range(at: 1))
    }

    private func extractImageUrl(_ content: String) -> String? {
        // Try <enclosure>, <media:content>, or <img> tag
        if let url = extractAttr(content, tag: "enclosure", attr: "url") { return url }
        if let url = extractAttr(content, tag: "media:content", attr: "url") { return url }
        let imgPattern = try! NSRegularExpression(pattern: "<img[^>]*src=[\"']([^\"']+)[\"']", options: .caseInsensitive)
        let nsContent = content as NSString
        let range = NSRange(location: 0, length: nsContent.length)
        if let match = imgPattern.firstMatch(in: content, range: range),
           match.range(at: 1).location != NSNotFound {
            return nsContent.substring(with: match.range(at: 1))
        }
        return nil
    }
}
