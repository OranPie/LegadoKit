import Foundation

public struct RssArticle: Codable, Sendable {
    public var origin: String = ""
    public var sort: String = ""
    public var title: String = ""
    public var order: Int64 = 0
    public var link: String = ""
    public var pubDate: String? = nil
    public var description: String? = nil
    public var content: String? = nil
    public var image: String? = nil
    public var group: String? = nil
    public var read: Bool = false
    public var variable: String? = nil
    public init() {}
}

extension RssArticle: RuleDataProtocol {}

public struct RssStar: Codable, Sendable {
    public var origin: String = ""
    public var sort: String = ""
    public var title: String = ""
    public var starTime: Int64 = 0
    public var link: String = ""
    public var pubDate: String? = nil
    public var description: String? = nil
    public var content: String? = nil
    public var image: String? = nil
    public var group: String? = nil
    public var variable: String? = nil
    public init() {}

    public func toRssArticle() -> RssArticle {
        var article = RssArticle()
        article.origin = origin
        article.sort = sort
        article.title = title
        article.link = link
        article.pubDate = pubDate
        article.description = description
        article.content = content
        article.image = image
        article.group = group
        article.variable = variable
        return article
    }
}
