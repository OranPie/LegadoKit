import Testing
import Foundation
@testable import LegadoKit

@Suite("AnalyzeRule Integration Tests")
struct AnalyzeRuleTests {

    let html = """
    <html><body>
    <div class="book-list">
        <div class="item">
            <h3>Book One</h3>
            <span class="author">Author A</span>
            <a href="/book/1">Detail</a>
        </div>
        <div class="item">
            <h3>Book Two</h3>
            <span class="author">Author B</span>
            <a href="/book/2">Detail</a>
        </div>
    </div>
    </body></html>
    """

    let json = """
    {"data":[
        {"name":"Book One","author":"Author A","url":"/book/1"},
        {"name":"Book Two","author":"Author B","url":"/book/2"}
    ]}
    """

    // MARK: - CSS Mode

    @Test func cssGetString() {
        let rule = AnalyzeRule()
        rule.setContent(html, baseUrl: "https://example.com")
        let result = rule.getString("h3@text")
        #expect(result.contains("Book One"))
    }

    @Test func cssGetElements() {
        let rule = AnalyzeRule()
        rule.setContent(html)
        let elements = rule.getElements("div.item")
        #expect(elements.count == 2)
    }

    @Test func cssGetStringList() {
        let rule = AnalyzeRule()
        rule.setContent(html)
        let list = rule.getStringList("h3@text")
        #expect(list?.count == 2)
        #expect(list?[0] == "Book One")
    }

    // MARK: - JSON Mode

    @Test func jsonGetString() {
        let rule = AnalyzeRule()
        rule.setContent(json)
        let result = rule.getString("$.data[0].name")
        #expect(result == "Book One")
    }

    @Test func jsonGetStringList() {
        let rule = AnalyzeRule()
        rule.setContent(json)
        let list = rule.getStringList("$.data[*].name")
        #expect(list?.count == 2)
        #expect(list?[1] == "Book Two")
    }

    @Test func jsonGetElements() {
        let rule = AnalyzeRule()
        rule.setContent(json)
        let elements = rule.getElements("$.data[*]")
        #expect(elements.count == 2)
    }

    @Test func jsonAutoDetect() {
        let rule = AnalyzeRule()
        rule.setContent(json)
        // Should auto-detect JSON mode
        let result = rule.getString("$.data[0].author")
        #expect(result == "Author A")
    }

    // MARK: - URL Resolution

    @Test func urlResolution() {
        let rule = AnalyzeRule()
        rule.setContent(html, baseUrl: "https://example.com/page/")
        let result = rule.getString("a@href", isUrl: true)
        #expect(result.hasPrefix("https://example.com"))
    }

    // MARK: - Regex Replacement (##)

    @Test func hashRegexReplacement() {
        let rule = AnalyzeRule()
        rule.setContent(html)
        // First verify what CSS returns without replacement
        let raw = rule.getString("h3@text")
        // Then test with replacement
        let result = rule.getString("h3@text##Book ##Novel ")
        // "Book One\nBook Two" → "Novel One\nNovel Two"
        #expect(result.contains("Novel"))
    }

    // MARK: - HTML Unescape

    @Test func htmlUnescape() {
        let rule = AnalyzeRule()
        rule.setContent("<p>Tom &amp; Jerry &lt;3&gt;</p>")
        let result = rule.getString("p@text", unescape: true)
        #expect(result.contains("Tom & Jerry"))
    }

    // MARK: - Variable System

    @Test func putAndGet() {
        let rule = AnalyzeRule()
        var book = Book()
        book.bookUrl = "https://example.com/book/1"
        rule.ruleData = book
        rule.put("testKey", value: "testValue")
        let result = rule.get("testKey")
        #expect(result == "testValue")
    }

    @Test func getBookName() {
        let rule = AnalyzeRule()
        var book = Book()
        book.name = "Test Book"
        rule.ruleData = book
        let result = rule.get("bookName")
        #expect(result == "Test Book")
    }

    @Test func getChapterTitle() {
        let rule = AnalyzeRule()
        var chapter = BookChapter()
        chapter.title = "Chapter 1"
        rule.chapter = chapter
        let result = rule.get("title")
        #expect(result == "Chapter 1")
    }

    // MARK: - Empty/Nil Handling

    @Test func emptyRuleReturnsEmpty() {
        let rule = AnalyzeRule()
        rule.setContent(html)
        #expect(rule.getString(nil) == "")
        #expect(rule.getString("") == "")
        #expect(rule.getStringList(nil) == nil)
        #expect(rule.getElements("").isEmpty)
    }
}

@Suite("URL Resolution Tests")
struct URLResolutionTests {

    @Test func absoluteUrlPassthrough() {
        let result = resolveURL("https://example.com/page", base: "https://other.com")
        #expect(result == "https://example.com/page")
    }

    @Test func relativeUrl() {
        let result = resolveURL("/book/1", base: "https://example.com/search")
        #expect(result == "https://example.com/book/1")
    }

    @Test func emptyUrl() {
        let result = resolveURL("", base: "https://example.com")
        #expect(result == "")
    }

    @Test func dataUrl() {
        let result = resolveURL("data:text/html,hello", base: "https://example.com")
        #expect(result.hasPrefix("data:"))
    }
}

@Suite("HTML Unescape Tests")
struct HTMLUnescapeTests {

    @Test func basicEntities() {
        #expect("&amp;".htmlUnescape() == "&")
        #expect("&lt;".htmlUnescape() == "<")
        #expect("&gt;".htmlUnescape() == ">")
        #expect("&quot;".htmlUnescape() == "\"")
        #expect("&#39;".htmlUnescape() == "'")
        #expect("&nbsp;".htmlUnescape() == " ")
    }

    @Test func numericEntities() {
        #expect("&#65;".htmlUnescape() == "A")
        #expect("&#x41;".htmlUnescape() == "A")
    }

    @Test func mixedContent() {
        let input = "Tom &amp; Jerry &lt;3&gt;"
        let result = input.htmlUnescape()
        #expect(result == "Tom & Jerry <3>")
    }

    @Test func noEntities() {
        #expect("hello world".htmlUnescape() == "hello world")
    }
}
