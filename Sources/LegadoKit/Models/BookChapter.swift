import Foundation

public struct BookChapter: Codable, Sendable {
    public var url: String = ""
    public var title: String = ""
    public var isVolume: Bool = false
    public var baseUrl: String = ""
    public var bookUrl: String = ""
    public var index: Int = 0
    public var isVip: Bool = false
    public var isPay: Bool = false
    public var resourceUrl: String? = nil
    public var tag: String? = nil
    public var wordCount: String? = nil
    public var start: Int64? = nil
    public var end: Int64? = nil
    public var startFragmentId: String? = nil
    public var endFragmentId: String? = nil
    public var variable: String? = nil
    public init() {}
}

extension BookChapter: RuleDataProtocol {}
