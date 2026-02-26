import Foundation

public struct Book: Codable, Sendable {
    public var bookUrl: String = ""
    public var tocUrl: String = ""
    public var origin: String = ""
    public var originName: String = ""
    public var name: String = ""
    public var author: String = ""
    public var kind: String? = nil
    public var customTag: String? = nil
    public var coverUrl: String? = nil
    public var customCoverUrl: String? = nil
    public var intro: String? = nil
    public var customIntro: String? = nil
    public var charset: String? = nil
    public var type: Int = 0
    public var group: Int64 = 0
    public var latestChapterTitle: String? = nil
    public var latestChapterTime: Int64 = 0
    public var lastCheckTime: Int64 = 0
    public var lastCheckCount: Int = 0
    public var totalChapterNum: Int = 0
    public var durChapterTitle: String? = nil
    public var durChapterIndex: Int = 0
    public var durChapterPos: Int = 0
    public var durChapterTime: Int64 = 0
    public var wordCount: String? = nil
    public var canUpdate: Bool = true
    public var order: Int = 0
    public var originOrder: Int = 0
    public var variable: String? = nil
    public var readConfig: ReadConfig? = nil
    public var syncTime: Int64 = 0
    public init() {}
}

extension Book: BaseBookProtocol {}

public struct ReadConfig: Codable, Sendable {
    public var reverseToc: Bool = false
    public var pageAnim: Int? = nil
    public var reSegment: Bool = false
    public var imageStyle: String? = nil
    public var useReplaceRule: Bool? = nil
    public var delTag: Int64 = 0
    public var ttsEngine: String? = nil
    public var splitLongChapter: Bool = true
    public init() {}
}
