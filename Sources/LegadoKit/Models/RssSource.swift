import Foundation

public struct RssSource: Codable, Sendable {
    public var sourceUrl: String = ""
    public var sourceName: String = ""
    public var sourceIcon: String = ""
    public var sourceGroup: String? = nil
    public var sourceComment: String? = nil
    public var enabled: Bool = true
    public var variableComment: String? = nil
    public var jsLib: String? = nil
    public var enabledCookieJar: Bool? = true
    public var concurrentRate: String? = nil
    public var header: String? = nil
    public var loginUrl: String? = nil
    public var loginUi: String? = nil
    public var loginCheckJs: String? = nil
    public var coverDecodeJs: String? = nil
    public var sortUrl: String? = nil
    public var singleUrl: Bool = false
    public var articleStyle: Int = 0
    public var ruleArticles: String? = nil
    public var ruleNextPage: String? = nil
    public var ruleTitle: String? = nil
    public var rulePubDate: String? = nil
    public var ruleDescription: String? = nil
    public var ruleImage: String? = nil
    public var ruleLink: String? = nil
    public var ruleContent: String? = nil
    public var contentWhitelist: String? = nil
    public var contentBlacklist: String? = nil
    public var shouldOverrideUrlLoading: String? = nil
    public var style: String? = nil
    public var enableJs: Bool = true
    public var loadWithBaseUrl: Bool = true
    public var injectJs: String? = nil
    public var lastUpdateTime: Int64 = 0
    public var customOrder: Int = 0
    public init() {}
}

extension RssSource: BaseSourceProtocol {
    public func getTag() -> String { sourceName }
    public func getKey() -> String { sourceUrl }
}
