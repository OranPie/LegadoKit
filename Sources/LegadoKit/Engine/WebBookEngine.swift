import Foundation

/// Port of Legado's WebBook — orchestrates search, book info, TOC, and content fetching.
public actor WebBookEngine {
    private let httpClient: HTTPClientProtocol

    public init(httpClient: HTTPClientProtocol = URLSessionHTTPClient.shared) {
        self.httpClient = httpClient
    }

    // MARK: - Search

    public func searchBooks(source: BookSource, keyword: String, page: Int = 1) async throws -> [SearchBook] {
        guard let searchUrl = source.searchUrl, !searchUrl.isEmpty else { return [] }

        let analyzeUrl = AnalyzeUrl(
            ruleUrl: searchUrl,
            key: keyword,
            page: page,
            source: source
        )
        let response = try await analyzeUrl.getStrResponse(httpClient: httpClient)
        guard !response.body.isEmpty else { return [] }

        let analyzeRule = AnalyzeRule(source: source)
        analyzeRule.setContent(response.body, baseUrl: response.url)

        guard let ruleSearch = source.ruleSearch,
              let bookListRule = ruleSearch.bookList, !bookListRule.isEmpty
        else { return [] }

        let elements = analyzeRule.getElements(bookListRule)
        var books: [SearchBook] = []

        for element in elements {
            analyzeRule.setContent(element)
            var book = SearchBook()
            book.origin = source.bookSourceUrl
            book.originName = source.bookSourceName
            book.type = source.bookSourceType
            book.originOrder = source.customOrder
            book.name = analyzeRule.getString(ruleSearch.name)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if book.name.isEmpty { continue }
            book.author = analyzeRule.getString(ruleSearch.author)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            book.bookUrl = analyzeRule.getString(ruleSearch.bookUrl, isUrl: true)
            if book.bookUrl.isEmpty { continue }
            book.coverUrl = analyzeRule.getString(ruleSearch.coverUrl, isUrl: true)
            book.intro = analyzeRule.getString(ruleSearch.intro)
            book.kind = analyzeRule.getString(ruleSearch.kind)
            book.latestChapterTitle = analyzeRule.getString(ruleSearch.lastChapter)
            book.wordCount = analyzeRule.getString(ruleSearch.wordCount)
            books.append(book)
        }
        return books
    }

    // MARK: - Book Info

    public func getBookInfo(source: BookSource, book: inout Book) async throws {
        let infoRule = source.ruleBookInfo

        // Handle init rule (redirect/preload)
        if let initRule = infoRule?.`init`, !initRule.isEmpty {
            let analyzeRule = AnalyzeRule(ruleData: book, source: source)
            analyzeRule.setContent(book.bookUrl, baseUrl: book.bookUrl)
            let result = analyzeRule.getString(initRule)
            if !result.isEmpty && result != book.bookUrl {
                book.bookUrl = result
            }
        }

        let analyzeUrl = AnalyzeUrl(
            ruleUrl: book.bookUrl,
            source: source,
            ruleData: book
        )
        let response = try await analyzeUrl.getStrResponse(httpClient: httpClient)
        guard !response.body.isEmpty else {
            throw LegadoError.emptyContent(url: book.bookUrl)
        }

        let analyzeRule = AnalyzeRule(ruleData: book, source: source)
        analyzeRule.setContent(response.body, baseUrl: response.url)

        guard let infoRule = infoRule else { return }

        let name = analyzeRule.getString(infoRule.name)
        if !name.isEmpty { book.name = name }
        let author = analyzeRule.getString(infoRule.author)
        if !author.isEmpty { book.author = author }
        let intro = analyzeRule.getString(infoRule.intro)
        if !intro.isEmpty { book.intro = intro }
        let kind = analyzeRule.getString(infoRule.kind)
        if !kind.isEmpty { book.kind = kind }
        let coverUrl = analyzeRule.getString(infoRule.coverUrl, isUrl: true)
        if !coverUrl.isEmpty { book.coverUrl = coverUrl }
        let lastChapter = analyzeRule.getString(infoRule.lastChapter)
        if !lastChapter.isEmpty { book.latestChapterTitle = lastChapter }
        let wordCount = analyzeRule.getString(infoRule.wordCount)
        if !wordCount.isEmpty { book.wordCount = wordCount }
        let tocUrl = analyzeRule.getString(infoRule.tocUrl, isUrl: true)
        if !tocUrl.isEmpty {
            book.tocUrl = tocUrl
        } else {
            book.tocUrl = book.bookUrl
        }
    }

    // MARK: - Chapter List

    public func getChapterList(source: BookSource, book: Book) async throws -> [BookChapter] {
        guard let tocRule = source.ruleToc,
              let chapterListRule = tocRule.chapterList, !chapterListRule.isEmpty
        else { throw LegadoError.emptyToc(bookUrl: book.bookUrl) }

        var chapters: [BookChapter] = []
        var tocUrl = book.tocUrl.isEmpty ? book.bookUrl : book.tocUrl
        var pageCount = 0
        let maxPages = 1000

        while !tocUrl.isEmpty && pageCount < maxPages {
            pageCount += 1
            let analyzeUrl = AnalyzeUrl(
                ruleUrl: tocUrl,
                source: source,
                ruleData: book
            )
            let response = try await analyzeUrl.getStrResponse(httpClient: httpClient)
            guard !response.body.isEmpty else { break }

            let analyzeRule = AnalyzeRule(ruleData: book, source: source)
            analyzeRule.setContent(response.body, baseUrl: response.url)

            let elements = analyzeRule.getElements(chapterListRule)
            for element in elements {
                analyzeRule.setContent(element)
                var chapter = BookChapter()
                chapter.bookUrl = book.bookUrl
                chapter.index = chapters.count
                chapter.title = analyzeRule.getString(tocRule.chapterName)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                chapter.url = analyzeRule.getString(tocRule.chapterUrl, isUrl: true)
                if chapter.url.isEmpty { chapter.url = tocUrl }
                chapter.baseUrl = response.url

                if let isVolumeRule = tocRule.isVolume, !isVolumeRule.isEmpty {
                    let v = analyzeRule.getString(isVolumeRule)
                    chapter.isVolume = !v.isEmpty && v != "false" && v != "0"
                }
                if let isVipRule = tocRule.isVip, !isVipRule.isEmpty {
                    let v = analyzeRule.getString(isVipRule)
                    chapter.isVip = !v.isEmpty && v != "false" && v != "0"
                }
                if let isPayRule = tocRule.isPay, !isPayRule.isEmpty {
                    let v = analyzeRule.getString(isPayRule)
                    chapter.isPay = !v.isEmpty && v != "false" && v != "0"
                }

                chapters.append(chapter)
            }

            // Pagination
            if let nextTocRule = tocRule.nextTocUrl, !nextTocRule.isEmpty {
                let nextUrl = analyzeRule.getString(nextTocRule, isUrl: true)
                if !nextUrl.isEmpty && nextUrl != tocUrl {
                    tocUrl = nextUrl
                } else {
                    break
                }
            } else {
                break
            }
        }

        guard !chapters.isEmpty else {
            throw LegadoError.emptyToc(bookUrl: book.bookUrl)
        }
        return chapters
    }

    // MARK: - Content

    public func getContent(source: BookSource, book: Book, chapter: BookChapter) async throws -> String {
        guard let contentRule = source.ruleContent,
              let contentRuleStr = contentRule.content, !contentRuleStr.isEmpty
        else { throw LegadoError.emptyContent(url: chapter.url) }

        var allContent = ""
        var contentUrl = chapter.url
        var pageCount = 0
        let maxPages = 1000

        while !contentUrl.isEmpty && pageCount < maxPages {
            pageCount += 1
            let analyzeUrl = AnalyzeUrl(
                ruleUrl: contentUrl,
                source: source,
                ruleData: book
            )
            let response = try await analyzeUrl.getStrResponse(httpClient: httpClient)
            guard !response.body.isEmpty else { break }

            let analyzeRule = AnalyzeRule(ruleData: book, source: source)
            analyzeRule.chapter = chapter
            analyzeRule.setContent(response.body, baseUrl: response.url)

            let content = analyzeRule.getString(contentRuleStr)
            if !allContent.isEmpty && !content.isEmpty {
                allContent += "\n"
            }
            allContent += content

            // Multi-page content
            if let nextRule = contentRule.nextContentUrl, !nextRule.isEmpty {
                let nextUrl = analyzeRule.getString(nextRule, isUrl: true)
                if !nextUrl.isEmpty && nextUrl != contentUrl {
                    contentUrl = nextUrl
                } else {
                    break
                }
            } else {
                break
            }
        }

        // Apply replaceRegex
        if let replaceRegex = contentRule.replaceRegex, !replaceRegex.isEmpty {
            allContent = applyReplaceRules(allContent, rules: replaceRegex)
        }

        return allContent
    }

    // MARK: - Explore

    public func exploreBooks(source: BookSource, url: String, page: Int = 1) async throws -> [SearchBook] {
        let analyzeUrl = AnalyzeUrl(
            ruleUrl: url,
            page: page,
            source: source
        )
        let response = try await analyzeUrl.getStrResponse(httpClient: httpClient)
        guard !response.body.isEmpty else { return [] }

        let analyzeRule = AnalyzeRule(source: source)
        analyzeRule.setContent(response.body, baseUrl: response.url)

        let ruleExplore = source.ruleExplore
        guard let bookListRule = ruleExplore?.bookList, !bookListRule.isEmpty else { return [] }

        let elements = analyzeRule.getElements(bookListRule)
        var books: [SearchBook] = []

        for element in elements {
            analyzeRule.setContent(element)
            var book = SearchBook()
            book.origin = source.bookSourceUrl
            book.originName = source.bookSourceName
            book.type = source.bookSourceType
            book.name = analyzeRule.getString(ruleExplore?.name)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if book.name.isEmpty { continue }
            book.author = analyzeRule.getString(ruleExplore?.author)
            book.bookUrl = analyzeRule.getString(ruleExplore?.bookUrl, isUrl: true)
            if book.bookUrl.isEmpty { continue }
            book.coverUrl = analyzeRule.getString(ruleExplore?.coverUrl, isUrl: true)
            book.intro = analyzeRule.getString(ruleExplore?.intro)
            book.kind = analyzeRule.getString(ruleExplore?.kind)
            book.latestChapterTitle = analyzeRule.getString(ruleExplore?.lastChapter)
            book.wordCount = analyzeRule.getString(ruleExplore?.wordCount)
            books.append(book)
        }
        return books
    }

    // MARK: - Helpers

    private func applyReplaceRules(_ content: String, rules: String) -> String {
        var result = content
        // replaceRegex format: "pattern##replacement" per line
        let lines = rules.components(separatedBy: "\n")
        for line in lines {
            let parts = line.components(separatedBy: "##")
            guard !parts.isEmpty, !parts[0].isEmpty else { continue }
            let pattern = parts[0]
            let replacement = parts.count > 1 ? parts[1] : ""
            result = AnalyzeByRegex.replace(result, pattern: pattern, replacement: replacement)
        }
        return result
    }
}
