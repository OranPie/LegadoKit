# LegadoKit — Detailed Development Guide

This document contains everything needed to implement LegadoKit: field-by-field model specs,
method-by-method engine logic, JS bridge API surface, and porting notes.

Reference repo: `legado-ref/` (gedoor/legado, cloned at depth=1)

---

## Table of Contents

1. [Data Models — Field-by-Field Specs](#1-data-models)
2. [Rule Engine — AnalyzeRule Logic](#2-rule-engine)
3. [Rule Analyzer — String Splitting](#3-rule-analyzer)
4. [AnalyzeUrl — URL Construction](#4-analyzeurl)
5. [JsExtensions — Complete JS Bridge API](#5-jsextensions)
6. [WebBook Engine — Orchestration Flow](#6-webbook-engine)
7. [Analyzer Implementations](#7-analyzer-implementations)
8. [QuickJS Integration Guide](#8-quickjs-integration)
9. [Porting Notes & Gotchas](#9-porting-notes)

---

## 1. Data Models

All models must be `Codable` and match Legado's JSON format exactly for source import compatibility.
Rule sub-objects can appear as either JSON objects or JSON strings in the source JSON — handle both.

### 1.1 BookSource

Reference: `legado-ref/app/src/main/java/io/legado/app/data/entities/BookSource.kt`

```swift
public struct BookSource: Codable, Sendable {
    // Identity
    public var bookSourceUrl: String = ""          // Primary key
    public var bookSourceName: String = ""
    public var bookSourceGroup: String? = nil
    public var bookSourceType: Int = 0             // 0=text, 1=audio, 2=image, 3=file
    public var bookSourceComment: String? = nil
    public var variableComment: String? = nil

    // State
    public var customOrder: Int = 0
    public var enabled: Bool = true
    public var enabledExplore: Bool = true
    public var lastUpdateTime: Int64 = 0
    public var respondTime: Int64 = 180000
    public var weight: Int = 0

    // Network (from BaseSource)
    public var concurrentRate: String? = nil       // e.g. "1/1000" = 1 req per 1000ms
    public var header: String? = nil               // JSON string: {"User-Agent": "..."}
    public var loginUrl: String? = nil
    public var loginUi: String? = nil              // JSON array of login UI fields
    public var loginCheckJs: String? = nil
    public var coverDecodeJs: String? = nil
    public var enabledCookieJar: Bool? = true
    public var jsLib: String? = nil                // Shared JS library code

    // URL patterns
    public var bookUrlPattern: String? = nil       // Regex for detail page URL
    public var exploreUrl: String? = nil           // Discovery URL (multi-line, title::url format)
    public var exploreScreen: String? = nil
    public var searchUrl: String? = nil            // Search URL with {{key}} and <page>

    // Rules (can be JSON object or JSON string)
    public var ruleSearch: SearchRule? = nil
    public var ruleExplore: ExploreRule? = nil
    public var ruleBookInfo: BookInfoRule? = nil
    public var ruleToc: TocRule? = nil
    public var ruleContent: ContentRule? = nil
    public var ruleReview: ReviewRule? = nil
}
```

Custom Codable init needed for rule fields — they can be either a JSON object or a JSON string:
```swift
// Example pattern for each rule field:
if let obj = try? container.decode(SearchRule.self, forKey: .ruleSearch) {
    self.ruleSearch = obj
} else if let str = try? container.decode(String.self, forKey: .ruleSearch),
          let data = str.data(using: .utf8) {
    self.ruleSearch = try? JSONDecoder().decode(SearchRule.self, from: data)
}
```

### 1.2 Rule Types

#### SearchRule
```swift
public struct SearchRule: Codable, Sendable {
    public var checkKeyWord: String? = nil   // Keyword validation regex
    public var bookList: String? = nil       // List container selector
    public var name: String? = nil           // Book name selector
    public var author: String? = nil
    public var intro: String? = nil
    public var kind: String? = nil           // Genre/category
    public var lastChapter: String? = nil
    public var updateTime: String? = nil
    public var bookUrl: String? = nil
    public var coverUrl: String? = nil
    public var wordCount: String? = nil
}
```

#### ExploreRule (same fields as SearchRule minus checkKeyWord)
```swift
public struct ExploreRule: Codable, Sendable {
    public var bookList: String? = nil
    public var name: String? = nil
    public var author: String? = nil
    public var intro: String? = nil
    public var kind: String? = nil
    public var lastChapter: String? = nil
    public var updateTime: String? = nil
    public var bookUrl: String? = nil
    public var coverUrl: String? = nil
    public var wordCount: String? = nil
}
```

#### BookInfoRule
```swift
public struct BookInfoRule: Codable, Sendable {
    public var `init`: String? = nil         // Initialization rule (redirect/preload)
    public var name: String? = nil
    public var author: String? = nil
    public var intro: String? = nil
    public var kind: String? = nil
    public var lastChapter: String? = nil
    public var updateTime: String? = nil
    public var coverUrl: String? = nil
    public var tocUrl: String? = nil         // TOC page URL (if different from book page)
    public var wordCount: String? = nil
    public var canReName: String? = nil
    public var downloadUrls: String? = nil
}
```

#### TocRule
```swift
public struct TocRule: Codable, Sendable {
    public var preUpdateJs: String? = nil    // JS to run before fetching
    public var chapterList: String? = nil    // Chapter list container
    public var chapterName: String? = nil
    public var chapterUrl: String? = nil
    public var formatJs: String? = nil       // JS to format chapter name
    public var isVolume: String? = nil       // Volume header detection
    public var isVip: String? = nil
    public var isPay: String? = nil
    public var updateTime: String? = nil
    public var nextTocUrl: String? = nil     // Pagination: next page URL
}
```

#### ContentRule
```swift
public struct ContentRule: Codable, Sendable {
    public var content: String? = nil        // Content body selector
    public var title: String? = nil
    public var nextContentUrl: String? = nil // Multi-page content: next page
    public var webJs: String? = nil          // WebView JS
    public var sourceRegex: String? = nil
    public var replaceRegex: String? = nil   // Content replacement regex
    public var imageStyle: String? = nil     // "DEFAULT" or "FULL"
    public var imageDecode: String? = nil    // Image decryption JS
    public var payAction: String? = nil
}
```

#### ReviewRule
```swift
public struct ReviewRule: Codable, Sendable {
    public var reviewUrl: String? = nil
    public var avatarRule: String? = nil
    public var contentRule: String? = nil
    public var postTimeRule: String? = nil
    public var reviewQuoteUrl: String? = nil
    public var voteUpUrl: String? = nil
    public var voteDownUrl: String? = nil
    public var postReviewUrl: String? = nil
    public var postQuoteUrl: String? = nil
    public var deleteUrl: String? = nil
}
```

### 1.3 Book

Reference: `legado-ref/app/src/main/java/io/legado/app/data/entities/Book.kt`

```swift
public struct Book: Codable, Sendable {
    public var bookUrl: String = ""          // Primary key
    public var tocUrl: String = ""
    public var origin: String = ""           // BookSource URL or "loc_book"
    public var originName: String = ""
    public var name: String = ""
    public var author: String = ""
    public var kind: String? = nil           // Genre tags, comma-separated
    public var customTag: String? = nil
    public var coverUrl: String? = nil
    public var customCoverUrl: String? = nil
    public var intro: String? = nil
    public var customIntro: String? = nil
    public var charset: String? = nil
    public var type: Int = 0                 // 0=text, 1=audio, 2=image, 3=file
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
    public var variable: String? = nil       // JSON string for custom variables
    public var readConfig: ReadConfig? = nil
    public var syncTime: Int64 = 0
}

public struct ReadConfig: Codable, Sendable {
    public var reverseToc: Bool = false
    public var pageAnim: Int? = nil
    public var reSegment: Bool = false
    public var imageStyle: String? = nil
    public var useReplaceRule: Bool? = nil
    public var delTag: Int64 = 0
    public var ttsEngine: String? = nil
    public var splitLongChapter: Bool = true
}
```

### 1.4 BookChapter

```swift
public struct BookChapter: Codable, Sendable {
    public var url: String = ""
    public var title: String = ""
    public var isVolume: Bool = false
    public var baseUrl: String = ""
    public var bookUrl: String = ""          // Foreign key → Book
    public var index: Int = 0
    public var isVip: Bool = false
    public var isPay: Bool = false
    public var resourceUrl: String? = nil    // Audio/resource URL
    public var tag: String? = nil
    public var wordCount: String? = nil
    public var start: Int64? = nil           // File offset (local books)
    public var end: Int64? = nil
    public var startFragmentId: String? = nil // EPUB
    public var endFragmentId: String? = nil
    public var variable: String? = nil
}
```

### 1.5 SearchBook

```swift
public struct SearchBook: Codable, Sendable {
    public var bookUrl: String = ""          // Primary key
    public var origin: String = ""           // BookSource URL
    public var originName: String = ""
    public var type: Int = 0
    public var name: String = ""
    public var author: String = ""
    public var kind: String? = nil
    public var coverUrl: String? = nil
    public var intro: String? = nil
    public var wordCount: String? = nil
    public var latestChapterTitle: String? = nil
    public var tocUrl: String = ""
    public var time: Int64 = 0
    public var variable: String? = nil
    public var originOrder: Int = 0
    public var chapterWordCountText: String? = nil
    public var chapterWordCount: Int = -1
    public var respondTime: Int = -1
}
```

### 1.6 RssSource

```swift
public struct RssSource: Codable, Sendable {
    public var sourceUrl: String = ""        // Primary key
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
    public var sortUrl: String? = nil        // Category/sort URL
    public var singleUrl: Bool = false
    public var articleStyle: Int = 0         // 0, 1, or 2
    // Flat rule strings (not nested objects like BookSource)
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
    public var style: String? = nil
    public var enableJs: Bool = true
    public var loadWithBaseUrl: Bool = true
    public var injectJs: String? = nil
    public var lastUpdateTime: Int64 = 0
    public var customOrder: Int = 0
}
```

### 1.7 RssArticle

```swift
public struct RssArticle: Codable, Sendable {
    public var origin: String = ""           // RssSource URL
    public var sort: String = ""
    public var title: String = ""
    public var order: Int64 = 0
    public var link: String = ""             // Article URL
    public var pubDate: String? = nil
    public var description: String? = nil
    public var content: String? = nil
    public var image: String? = nil
    public var read: Bool = false
    public var variable: String? = nil
}
```

### 1.8 Protocols

```swift
// Port of RuleDataInterface
public protocol RuleDataProtocol: Sendable {
    var variable: String? { get set }
    mutating func putVariable(key: String, value: String?)
    func getVariable(key: String) -> String?
}

// Port of BaseSource
public protocol BaseSourceProtocol: Sendable {
    var concurrentRate: String? { get }
    var header: String? { get }
    var loginUrl: String? { get }
    var loginUi: String? { get }
    var enabledCookieJar: Bool? { get }
    var jsLib: String? { get }
    func getTag() -> String
    func getKey() -> String
}

// Port of BaseBook
public protocol BaseBookProtocol: RuleDataProtocol {
    var name: String { get set }
    var author: String { get set }
    var bookUrl: String { get set }
    var kind: String? { get set }
    var wordCount: String? { get set }
}
```

### 1.9 LegadoError

```swift
public enum LegadoError: Error, Sendable {
    case emptyContent(url: String)
    case emptyToc(bookUrl: String)
    case sourceNotFound(url: String)
    case networkError(underlying: Error)
    case jsError(message: String)
    case ruleParseError(rule: String, detail: String)
    case decodingError(detail: String)
    case timeout
    case cancelled
    case invalidData
}
```

---

## 2. Rule Engine — AnalyzeRule

Reference: `legado-ref/app/src/main/java/io/legado/app/model/analyzeRule/AnalyzeRule.kt`

This is the heart of LegadoKit. It takes content (HTML/JSON/text) and a rule string,
dispatches to the appropriate analyzer, and returns extracted data.

### 2.1 RuleMode Enum

```swift
public enum RuleMode: Sendable {
    case css       // Default — SwiftSoup CSS selectors
    case xPath     // XPath queries via Fuzi
    case json      // JSONPath queries via Sextant
    case js        // JavaScript evaluation via QuickJS
    case regex     // Regex matching
}
```

Mode detection priority (in SourceRule init):
1. `@XPath:` prefix → `.xPath`, strip prefix
2. `@Json:` prefix → `.json`, strip prefix
3. `@CSS:` or `@@` prefix → `.css`, strip prefix
4. If content is JSON, or rule starts with `$.` or `$[` → `.json`
5. If rule starts with `/` → `.xPath`
6. Otherwise → `.css`

### 2.2 SourceRule

Parsed representation of a single rule segment after splitting.

```swift
public struct SourceRule: Sendable {
    public var mode: RuleMode
    public var rule: String                    // The actual rule after prefix stripping
    public var replaceRegex: String = ""       // ## regex pattern
    public var replacement: String = ""        // ## replacement string
    public var replaceFirst: Bool = false      // ## has 4th segment = replaceFirst

    // @put variables
    public var putMap: [String: String] = [:]

    // Placeholder parameters for @get and {{}}
    public var ruleParam: [String] = []
    public var ruleType: [Int] = []            // -2 = @get, -1 = {{}}, >0 = $N capture group
}
```

### 2.3 splitSourceRule(ruleStr, allInOne) → [SourceRule]

This is the most complex method. It parses a rule string into a list of SourceRule segments.

**Logic:**
1. If `allInOne` and rule starts with `:` → set mode to `.regex`, strip `:`
2. Match `JS_PATTERN` to find `@js:` and `<js>...</js>` blocks
3. For each JS match:
   - Text before the JS block → create SourceRule with detected mode
   - JS block content → create SourceRule with `.js` mode
4. Remaining text after last JS block → create SourceRule with detected mode
5. Return list

### 2.4 SourceRule Init — Placeholder Extraction

After mode detection, the SourceRule init processes the rule string:

**Phase 1: @put extraction**
- Pattern: `@put:(\{[^}]+?\})`
- Extracts `@put:{key1:value1, key2:value2}` → stores in `putMap`
- Removes @put from rule string

**Phase 2: @get and {{}} extraction**
- Pattern matches `@get:\{[^}]+?\}` and `\{\{[^}]+?\}\}`
- For each match:
  - `@get:{key}` → type = -2 (getRuleType)
  - `{{expression}}` → type = -1 (jsRuleType)
  - Literal text between matches → type = 0
- Stores in `ruleParam[]` and `ruleType[]`

**Phase 3: ## regex extraction**
- Splits remaining rule by `##`:
  - `[0]` = main rule
  - `[1]` = regex pattern
  - `[2]` = replacement string
  - `[3]` = if present, `replaceFirst = true`
- Within regex, matches `$\d{1,2}` for capture group references

### 2.5 makeUpRule(result) — Reconstruct Rule

Processes `ruleParam[]` in reverse order, replacing placeholders:
- type > 0: capture group `$N` → extract from result (if List<String>)
- type == -1 (`{{}}`): evaluate as JS or as nested rule
- type == -2 (`@get:{key}`): retrieve stored variable
- type == 0: literal text

After reconstruction, splits by `##` again to extract final regex/replacement.

### 2.6 getString(ruleList, content, isUrl, unescape) → String?

Main extraction method:
```
for each sourceRule in ruleList:
    1. putRule() — store @put variables
    2. makeUpRule(result) — replace placeholders
    3. Execute based on mode:
       - .js    → evalJS(rule, result)
       - .json  → AnalyzeByJSONPath(result).getString(rule)
       - .xPath → AnalyzeByXPath(result).getString(rule)
       - .css   → AnalyzeByCSS(result).getString(rule)
       - .regex → AnalyzeByRegex.getString(result, rule)
    4. Apply replaceRegex if present
    5. result = output (feeds into next rule)

if isUrl: resolve to absolute URL
if unescape: decode HTML entities
return result
```

### 2.7 getStringList(ruleList, content, isUrl) → [String]

Same as getString but returns array. If result is a String, splits by `\n`.
If isUrl, resolves each URL to absolute.

### 2.8 getElements(ruleStr) → [Any]

For extracting lists of elements (e.g., book list, chapter list):
- Calls `splitSourceRule(ruleStr, allInOne: true)`
- For `.regex` mode: `AnalyzeByRegex.getElements()`
- For other modes: dispatches to appropriate analyzer's `getElements()`

### 2.9 Variable System (@put / @get)

**put(key, value)** — stores in priority order:
1. chapter (if available)
2. book (if available)
3. ruleData
4. source

**get(key)** — retrieves in same priority order.
Special keys: `"bookName"` → book.name, `"title"` → chapter.title

### 2.10 JS Evaluation (evalJS)

Bindings exposed to JavaScript:
```
java       → AnalyzeRule instance (for calling getString etc. from JS)
cookie     → CookieStore
cache      → CacheManager
source     → BookSource/RssSource
book       → Book
baseUrl    → current base URL
chapter    → BookChapter
title      → chapter title
src        → content
result     → current result
nextChapterUrl → next chapter URL
rssArticle → RssArticle
```

---

## 3. Rule Analyzer — String Splitting

Reference: `legado-ref/app/src/main/java/io/legado/app/model/analyzeRule/RuleAnalyzer.kt`

A state-machine string parser that splits rule strings by delimiters while respecting
balanced brackets, quotes, and nested selectors.

### 3.1 Core State

```swift
class RuleAnalyzer {
    let queue: String          // Input string
    var pos: Int = 0           // Current position
    var start: Int = 0         // Start of current field
    var startX: Int = 0        // Start of current rule
    var rule: [String] = []    // Output: split rules
    var step: Int = 0          // Length of delimiter found
    var elementsType: String = "" // Current delimiter
}
```

### 3.2 Key Methods

**trim()** — Skip leading `@` or whitespace (chars < `!`)

**consumeTo(seq)** → Bool — Find substring, set pos to match position

**consumeToAny(seq...)** → Bool — Find any of multiple substrings
- Scans char by char
- At each position, checks if any seq matches via regionMatches
- Sets `step` to matched delimiter length

**chompCodeBalanced(open, close)** → Bool — Extract balanced braces
- Tracks nesting depth for `[]` and `open/close` separately
- Handles escape char `\` (skips next char)
- Handles quotes `'` and `"` (content inside quotes is literal)
- Returns true if balanced

**chompRuleBalanced(open, close)** → Bool — Simpler version
- No escape handling (XPath/CSS don't use backslash escapes in quotes)
- Only tracks `open/close` nesting

**splitRule(split...)** → [String] — Main recursive splitter
- Phase 1 (single delimiter): find first occurrence
- Phase 2 (recursive): find any delimiter, handle nested selectors `[]` and `()`
- If selector contains delimiter, skip it using chompBalanced
- Recurse for remaining text

**innerRule(inner, startStep, endStep, transform)** → String
- Find all occurrences of `inner` pattern (e.g., `{$.`)
- Extract balanced content using chompCodeBalanced
- Apply transform function to extracted content
- Return accumulated result

### 3.3 Rule Splitting Examples

```
"div.item@text&&a@href"
  → splitRule("&&") → ["div.item@text", "a@href"]

"$.list[*]||$.data[*]"
  → splitRule("||") → ["$.list[*]", "$.data[*]"]

"div.item%%a.title%%a@href"
  → splitRule("%%") → ["div.item", "a.title", "a@href"]
```

Delimiter semantics:
- `&&` — chain: output of rule1 feeds into rule2
- `||` — fallback: try rule1, if empty try rule2
- `%%` — parallel: extract multiple fields from same elements

---

## 4. AnalyzeUrl — URL Construction

Reference: `legado-ref/app/src/main/java/io/legado/app/model/analyzeRule/AnalyzeUrl.kt`

Builds HTTP requests from URL rule strings with variable substitution, JS execution,
and option parsing.

### 4.1 Constructor Flow

```
1. Extract URL options (strip query params from baseUrl)
2. Get headers from source (or use provided headerMap)
3. Extract proxy from headers if present
4. Call initUrl()
5. Extract domain for cookie management
```

### 4.2 initUrl() — Three Phases

**Phase 1: analyzeJs()** — Execute JS blocks in URL
- Pattern: `@js:` (to end) or `<js>...</js>`
- For each match: evaluate JS, result becomes new URL
- `@result` in non-JS text is replaced with current result

**Phase 2: replaceKeyPageJs()** — Replace `{{}}` and `<page>` patterns
- `{{expression}}` → evaluate as JS, replace with result
  - If result is Double with no fractional part, format as Int
- `<item1,item2,item3>` → select by page index (0-based)
  - If page exceeds list, use last item

**Phase 3: analyzeUrl()** — Parse URL and options
- Split URL at first `,{` → base URL + JSON options
- Resolve to absolute URL using baseUrl
- Parse JSON options:

```swift
struct UrlOption: Codable {
    var method: String?        // "GET" or "POST"
    var charset: String?       // Encoding for params
    var headers: ???            // Map or JSON string
    var body: ???               // String, Map, or List
    var origin: String?
    var retry: Int?
    var type: String?          // Response type ("hex", etc.)
    var webView: ???            // Bool or String
    var webJs: String?
    var js: String?            // JS to evaluate for final URL
    var serverID: Int64?
    var webViewDelayTime: Int64?
}
```

- For GET: extract query string, encode params
- For POST: if body not JSON/XML, parse as form fields

### 4.3 Parameter Encoding

```
charset = "escape" → JavaScript-style escape encoding
charset = nil      → UTF-8
For query strings: check if already encoded, use RFC3986 if not
For form data: parse key=value&key=value, encode each part
```

### 4.4 getStrResponse() — HTTP Execution

```
1. If type is set → return hex-encoded byte array
2. Apply rate limiting (concurrentRate from source)
3. Set cookies from CookieStore
4. Execute request:
   - POST with JSON body → postJson()
   - POST with form body → postForm()
   - GET → get(url, query)
5. If response is XML without declaration → prepend <?xml version="1.0"?>
6. Save response cookies to CookieStore
7. Return StrResponse(url, body, headers)
```

### 4.5 JS Execution in URLs

Bindings available:
```
java, baseUrl, cookie, cache, page, key, speakText, speakSpeed, book, source, result
```

---

## 5. JsExtensions — Complete JS Bridge API

Reference: `legado-ref/app/src/main/java/io/legado/app/help/JsExtensions.kt`

These functions are registered on the `java` object in the JS context.
Called from book source JS as `java.functionName(args)`.

### 5.1 Network (CRITICAL — most sources use these)

| JS Call | Swift Signature | Description |
|---------|----------------|-------------|
| `java.ajax(url)` | `ajax(_ url: Any) async throws -> String?` | HTTP GET, returns body. url can be String or StrResponse-like object |
| `java.ajaxAll(urlList)` | `ajaxAll(_ urls: [String]) async throws -> [StrResponse]` | Concurrent HTTP requests |
| `java.connect(urlStr)` | `connect(_ url: String) async throws -> StrResponse` | HTTP GET with full response |
| `java.connect(urlStr, header)` | `connect(_ url: String, header: String?) async throws -> StrResponse` | HTTP GET with custom headers |
| `java.post(url, body, headers)` | `post(_ url: String, body: String, headers: [String:String]) async throws -> Response` | HTTP POST |
| `java.get(url, headers)` | `get(_ url: String, headers: [String:String]) async throws -> Response` | HTTP GET |
| `java.head(url, headers)` | `head(_ url: String, headers: [String:String]) async throws -> Response` | HTTP HEAD |

### 5.2 Encoding/Decoding

| JS Call | Swift Signature | Description |
|---------|----------------|-------------|
| `java.base64Encode(str)` | `base64Encode(_ str: String) -> String` | Base64 encode |
| `java.base64Encode(str, flags)` | `base64Encode(_ str: String, flags: Int) -> String` | Base64 encode with flags |
| `java.base64Decode(str)` | `base64Decode(_ str: String) -> String` | Base64 decode to UTF-8 |
| `java.base64Decode(str, charset)` | `base64Decode(_ str: String, charset: String) -> String` | Base64 decode with charset |
| `java.base64DecodeToByteArray(str)` | `base64DecodeToByteArray(_ str: String) -> [UInt8]?` | Base64 decode to bytes |
| `java.hexEncodeToString(str)` | `hexEncodeToString(_ str: String) -> String` | UTF-8 → hex string |
| `java.hexDecodeToString(hex)` | `hexDecodeToString(_ hex: String) -> String` | Hex → UTF-8 string |
| `java.hexDecodeToByteArray(hex)` | `hexDecodeToByteArray(_ hex: String) -> [UInt8]` | Hex → bytes |
| `java.strToBytes(str)` | `strToBytes(_ str: String) -> [UInt8]` | String → UTF-8 bytes |
| `java.strToBytes(str, charset)` | `strToBytes(_ str: String, charset: String) -> [UInt8]` | String → bytes with charset |
| `java.bytesToStr(bytes)` | `bytesToStr(_ bytes: [UInt8]) -> String` | UTF-8 bytes → String |
| `java.bytesToStr(bytes, charset)` | `bytesToStr(_ bytes: [UInt8], charset: String) -> String` | Bytes → String with charset |
| `java.encodeURI(str)` | `encodeURI(_ str: String) -> String` | URL encode (UTF-8) |
| `java.encodeURI(str, enc)` | `encodeURI(_ str: String, enc: String) -> String` | URL encode with charset |

### 5.3 Cryptography

| JS Call | Swift Signature | Description |
|---------|----------------|-------------|
| `java.md5Encode(str)` | `md5Encode(_ str: String) -> String` | MD5 hash (32 chars) |
| `java.md5Encode16(str)` | `md5Encode16(_ str: String) -> String` | MD5 hash (16 chars, middle) |
| `java.sha1Encode(str)` | `sha1Encode(_ str: String) -> String` | SHA-1 hash |
| `java.sha256Encode(str)` | `sha256Encode(_ str: String) -> String` | SHA-256 hash |
| `java.aesEncrypt(data, key, iv, transformation)` | `aesEncrypt(...)` | AES encryption |
| `java.aesDecrypt(data, key, iv, transformation)` | `aesDecrypt(...)` | AES decryption |
| `java.desEncrypt(data, key, iv, transformation)` | `desEncrypt(...)` | DES encryption |
| `java.desDecrypt(data, key, iv, transformation)` | `desDecrypt(...)` | DES decryption |

### 5.4 Cookie Management

| JS Call | Swift Signature | Description |
|---------|----------------|-------------|
| `cookie.getCookie(tag)` | `getCookie(_ tag: String) -> String` | Get all cookies for domain |
| `cookie.getCookie(tag, key)` | `getCookie(_ tag: String, key: String?) -> String` | Get specific cookie value |

Note: In Legado, cookie functions are on the `cookie` object, not `java`.

### 5.5 String/Format

| JS Call | Swift Signature | Description |
|---------|----------------|-------------|
| `java.htmlFormat(str)` | `htmlFormat(_ str: String) -> String` | Format HTML, keep images |
| `java.t2s(text)` | `t2s(_ text: String) -> String` | Traditional → Simplified Chinese |
| `java.s2t(text)` | `s2t(_ text: String) -> String` | Simplified → Traditional Chinese |
| `java.toNumChapter(s)` | `toNumChapter(_ s: String?) -> String?` | Convert chapter number format |
| `java.toURL(url)` | `toURL(_ url: String) -> JsURL` | Create URL object |
| `java.toURL(url, baseUrl)` | `toURL(_ url: String, baseUrl: String?) -> JsURL` | Create URL with base |

### 5.6 Utility

| JS Call | Swift Signature | Description |
|---------|----------------|-------------|
| `java.log(msg)` | `log(_ msg: Any?) -> Any?` | Debug log, returns msg |
| `java.logType(any)` | `logType(_ any: Any?)` | Log object type |
| `java.randomUUID()` | `randomUUID() -> String` | Generate UUID |
| `java.timeFormat(time)` | `timeFormat(_ time: Int64) -> String` | Format timestamp |
| `java.timeFormatUTC(time, format, sh)` | `timeFormatUTC(...)` | Format with timezone |
| `java.getWebViewUA()` | `getWebViewUA() -> String` | Get user agent string |

### 5.7 Cache

| JS Call | Swift Signature | Description |
|---------|----------------|-------------|
| `cache.get(key)` | `getCache(_ key: String) -> String?` | Get cached value |
| `cache.put(key, value)` | `putCache(_ key: String, value: String)` | Store cached value |
| `cache.put(key, value, deadline)` | `putCache(_ key: String, value: String, deadline: Int)` | Store with TTL |

### 5.8 File Operations (lower priority for initial implementation)

| JS Call | Description |
|---------|-------------|
| `java.downloadFile(url)` | Download file, return path |
| `java.cacheFile(url)` | Cache text file |
| `java.cacheFile(url, saveTime)` | Cache with TTL |
| `java.importScript(path)` | Import JS from URL/file |
| `java.readTxtFile(path)` | Read text file |
| `java.readTxtFile(path, charset)` | Read with charset |

### 5.9 Implementation Priority

**Must have (Phase 3):**
- ajax, connect, ajaxAll, get, post
- base64Encode/Decode, hexEncode/Decode
- md5Encode, sha256Encode, aesEncrypt/Decrypt
- cookie.getCookie
- cache.get/put
- log, logType
- encodeURI, htmlFormat
- strToBytes, bytesToStr

**Nice to have (Phase 6+):**
- t2s/s2t (Chinese conversion — needs dictionary data)
- queryTTF, replaceFont (font manipulation)
- File operations (downloadFile, readTxtFile, etc.)
- Archive operations (unzip, unrar, un7z)
- WebView functions (not applicable on watchOS)

---

## 6. WebBook Engine — Orchestration Flow

Reference: `legado-ref/app/src/main/java/io/legado/app/model/webBook/WebBook.kt`

### 6.1 searchBooks(source, keyword, page)

```
1. Build search URL from source.searchUrl
   - Replace {{key}} with keyword
   - Replace {{page}} / <page> with page number
2. AnalyzeUrl(searchUrl, key=keyword, page=page, source=source)
3. Fetch response: analyzeUrl.getStrResponse()
4. Parse response with BookListParser:
   a. AnalyzeRule.setContent(response.body)
   b. Get book list elements: analyzeRule.getElements(ruleSearch.bookList)
   c. For each element:
      - Extract name, author, bookUrl, coverUrl, intro, kind, lastChapter, wordCount
      - Create SearchBook
   d. Return [SearchBook]
```

### 6.2 getBookInfo(source, book)

```
1. If ruleBookInfo.init is set:
   - Evaluate init rule (may redirect to different URL)
2. AnalyzeUrl(book.bookUrl, source=source)
3. Fetch response
4. Parse with BookInfoParser:
   a. AnalyzeRule.setContent(response.body)
   b. Extract: name, author, intro, kind, coverUrl, lastChapter, tocUrl, wordCount
   c. Update book fields
   d. Return updated Book
```

### 6.3 getChapterList(source, book)

```
1. AnalyzeUrl(book.tocUrl, source=source)
2. Fetch response
3. Parse with ChapterListParser:
   a. AnalyzeRule.setContent(response.body)
   b. Get chapter elements: analyzeRule.getElements(ruleToc.chapterList)
   c. For each element:
      - Extract chapterName, chapterUrl
      - Apply formatJs if present
      - Detect isVolume, isVip, isPay
      - Create BookChapter with index
   d. Handle pagination:
      - If ruleToc.nextTocUrl is set, extract next page URL
      - Recursively fetch and append chapters
      - Safety: max 1000 pages to prevent infinite loops
   e. Return [BookChapter]
```

### 6.4 getContent(source, book, chapter)

```
1. AnalyzeUrl(chapter.url, source=source)
2. Fetch response
3. Parse with ContentParser:
   a. AnalyzeRule.setContent(response.body)
   b. Extract content: analyzeRule.getString(ruleContent.content)
   c. Handle multi-page content:
      - If ruleContent.nextContentUrl is set, extract next page URL
      - Recursively fetch and append content
      - Safety: max 1000 pages
   d. Apply replaceRegex rules (content cleanup)
   e. Return content string
```

### 6.5 exploreBooks(source, url, page)

Same flow as searchBooks but uses `ruleExplore` instead of `ruleSearch`.
The URL comes from `source.exploreUrl` (multi-line format: `title::url`).

### 6.6 RSS Flow

Reference: `legado-ref/app/src/main/java/io/legado/app/model/rss/Rss.kt`

**getArticles(source, sortUrl, page):**
```
1. Build URL from sortUrl or source.sourceUrl
2. Fetch response
3. If source.ruleArticles is empty:
   - Use RssParserDefault: parse standard RSS/Atom XML
   - Extract <item> elements with title, link, description, pubDate, image
4. Else:
   - Use RssParserByRule: apply custom rules via AnalyzeRule
   - Extract articles using ruleArticles, ruleTitle, ruleLink, etc.
   - Handle pagination via ruleNextPage
5. Return ([RssArticle], nextPageUrl)
```

**getContent(source, article):**
```
1. AnalyzeUrl(article.link, source=source)
2. Fetch response
3. AnalyzeRule.getString(source.ruleContent)
4. Return content HTML string
```

---

## 7. Analyzer Implementations

### 7.1 AnalyzeByCSS (SwiftSoup)

Reference: `legado-ref/app/src/main/java/io/legado/app/model/analyzeRule/AnalyzeByJSoup.kt`

Legado's JSoup analyzer uses a custom selector syntax on top of CSS:

**Selector format:** `cssSelector@attr` or `cssSelector@text`

Special `@attr` values:
- `@text` → element.text() (visible text only)
- `@textNodes` → direct text nodes (not children)
- `@ownText` → element.ownText()
- `@html` → element.html() (inner HTML)
- `@outerHtml` → element.outerHtml()
- `@all` → element.outerHtml() (alias)
- `@tag` → element.tagName()
- `@src` → element.attr("src")
- `@href` → element.attr("href")
- `@data-xxx` → element.attr("data-xxx")
- No `@` → element.text()

**List selectors:** `cssSelector!N` → get Nth element (0-based, negative from end)

**Methods to implement:**
```swift
class AnalyzeByCSS {
    private var document: SwiftSoup.Document

    init(_ content: Any) // String → parse HTML, Element → use directly

    func getString(rule: String) -> String?
    func getStringList(rule: String) -> [String]
    func getElements(rule: String) -> [SwiftSoup.Element]
    func getElement(rule: String) -> SwiftSoup.Element?
}
```

**getString logic:**
1. Split rule by `@` → [selector, attr]
2. If no selector, use root element
3. Select elements with CSS selector
4. Extract attribute from each element
5. Join with `\n`

**getElements logic:**
1. Split rule by `@` → get selector part only
2. Handle `!N` suffix for index selection
3. `document.select(cssSelector)` → Elements

### 7.2 AnalyzeByXPath (Fuzi)

Reference: `legado-ref/app/src/main/java/io/legado/app/model/analyzeRule/AnalyzeByXPath.kt`

Uses standard XPath 1.0 expressions. Fuzi wraps libxml2's XPath engine.

**Methods:**
```swift
class AnalyzeByXPath {
    private var document: Fuzi.HTMLDocument

    init(_ content: Any) // String → parse HTML

    func getString(rule: String) -> String?
    func getStringList(rule: String) -> [String]
    func getElements(rule: String) -> [Fuzi.XMLElement]
}
```

**Rule splitting:** Rules can be chained with `|` (XPath union) or `&&` (Legado chain).

**getString logic:**
1. Evaluate XPath
2. If result is node set → extract text content from each node, join with `\n`
3. If result is string → return directly

### 7.3 AnalyzeByJSONPath (Sextant)

Reference: `legado-ref/app/src/main/java/io/legado/app/model/analyzeRule/AnalyzeByJSonPath.kt`

Uses JSONPath expressions (Jayway syntax, which Sextant implements).

**Methods:**
```swift
class AnalyzeByJSONPath {
    private var json: Any // Parsed JSON (Dictionary, Array, or String)

    init(_ content: Any) // String → JSONSerialization, or pass through

    func getString(rule: String) -> String?
    func getStringList(rule: String) -> [String]
    func getObject(rule: String) -> Any?
    func getList(rule: String) -> [Any]
}
```

**Rule format:** Standard JSONPath: `$.store.book[*].title`, `$..author`, etc.

**getString logic:**
1. Evaluate JSONPath against JSON object
2. If result is array → join elements with `\n`
3. If result is single value → convert to string

### 7.4 AnalyzeByRegex

Reference: `legado-ref/app/src/main/java/io/legado/app/model/analyzeRule/AnalyzeByRegex.kt`

**Methods:**
```swift
class AnalyzeByRegex {
    static func getString(content: String, rule: String) -> String?
    static func getStringList(content: String, rule: String) -> [String]
    static func getElements(content: String, rule: String) -> [String]
}
```

**getElements logic (for `%%` parallel extraction):**
1. First rule segment is the container regex (with capture groups)
2. Remaining segments are field extraction patterns
3. For each match of container regex:
   - Apply field patterns using `$N` capture group references
   - Build result strings

---

## 8. QuickJS Integration Guide

### 8.1 C Target Setup

The `CQuickJS` target contains vendored sources from bellard.org/quickjs (2025-04-26).

Files needed:
```
quickjs.c, quickjs.h, quickjs-atom.h, quickjs-opcode.h
quickjs-libc.c, quickjs-libc.h
libregexp.c, libregexp.h, libregexp-opcode.h
libunicode.c, libunicode.h, libunicode-table.h
cutils.c, cutils.h
dtoa.c, dtoa.h
list.h
```

Public headers (in `include/`): `quickjs.h`, `quickjs-libc.h`

### 8.2 JSEngine Actor — Core API

```swift
import CQuickJS

public actor JSEngine {
    private let runtime: OpaquePointer   // JSRuntime*
    private let context: OpaquePointer   // JSContext*

    public init() {
        runtime = JS_NewRuntime()
        context = JS_NewContext(runtime)
        // Set memory/stack limits for safety
        JS_SetMemoryLimit(runtime, 64 * 1024 * 1024)  // 64MB
        JS_SetMaxStackSize(runtime, 1024 * 1024)       // 1MB stack
    }

    deinit {
        JS_FreeContext(context)
        JS_FreeRuntime(runtime)
    }

    public func evaluate(_ script: String) throws -> Any? {
        let result = JS_Eval(context, script, script.utf8.count,
                            "<eval>", Int32(JS_EVAL_TYPE_GLOBAL))
        if JS_IsException(result) != 0 {
            let exception = JS_GetException(context)
            let msg = extractString(exception)
            JS_FreeValue(context, exception)
            throw LegadoError.jsError(message: msg ?? "Unknown JS error")
        }
        defer { JS_FreeValue(context, result) }
        return convertToSwift(result)
    }
}
```

### 8.3 Value Bridging

```swift
// QuickJS JSValue → Swift
func convertToSwift(_ jsVal: CQuickJS.JSValue) -> Any? {
    if JS_IsString(jsVal) != 0 {
        return extractString(jsVal)
    } else if JS_IsNumber(jsVal) != 0 {
        var d: Double = 0
        JS_ToFloat64(context, &d, jsVal)
        return d
    } else if JS_IsBool(jsVal) != 0 {
        return JS_ToBool(context, jsVal) != 0
    } else if JS_IsNull(jsVal) != 0 || JS_IsUndefined(jsVal) != 0 {
        return nil
    } else if JS_IsArray(context, jsVal) != 0 {
        // iterate with JS_GetPropertyUint32
    } else if JS_IsObject(jsVal) != 0 {
        // iterate properties with JS_GetOwnPropertyNames
    }
    return nil
}

// Swift → QuickJS JSValue
func convertToJS(_ value: Any?) -> CQuickJS.JSValue {
    switch value {
    case nil:                       return JS_NULL
    case let s as String:           return JS_NewString(context, s)
    case let n as Double:           return JS_NewFloat64(context, n)
    case let n as Int:              return JS_NewInt64(context, Int64(n))
    case let b as Bool:             return JS_NewBool(context, b ? 1 : 0)
    case let arr as [Any]:          // create JS array, set each element
    case let dict as [String: Any]: // create JS object, set each property
    default:                        return JS_UNDEFINED
    }
}
```

### 8.4 Registering Swift Functions in JS

```swift
// Register a Swift function as a JS global function
func registerFunction(name: String, argCount: Int,
                      body: @escaping JSCFunction) {
    let func_val = JS_NewCFunction(context, body, name, Int32(argCount))
    let global = JS_GetGlobalObject(context)
    JS_SetPropertyStr(context, global, name, func_val)
    JS_FreeValue(context, global)
}

// For object methods (java.ajax, cookie.getCookie, etc.):
func registerObject(name: String, methods: [(String, Int, JSCFunction)]) {
    let obj = JS_NewObject(context)
    for (methodName, argCount, fn) in methods {
        let func_val = JS_NewCFunction(context, fn, methodName, Int32(argCount))
        JS_SetPropertyStr(context, obj, methodName, func_val)
    }
    let global = JS_GetGlobalObject(context)
    JS_SetPropertyStr(context, global, name, obj)
    JS_FreeValue(context, global)
}
```

### 8.5 Async JS Functions (ajax, connect)

QuickJS doesn't natively support Swift async. Strategy:

**Option A (simpler, recommended for initial impl):**
- Run HTTP synchronously within the JS evaluation context
- Since JSEngine is an actor, this blocks only the actor, not the main thread
- Use a semaphore or `Task { await ... }.value` pattern within the C callback

**Option B (proper async):**
- Use `JS_NewPromiseCapability` to create a JS Promise
- Return the promise from the C callback
- Swift side fulfills the promise after async HTTP completes
- Requires QuickJS event loop integration

### 8.6 JsExtensions Registration

```swift
extension JSEngine {
    func registerLegadoExtensions(
        httpClient: HTTPClientProtocol,
        cookieStore: CookieStore,
        cacheManager: CacheManager
    ) {
        // Register "java" object with all methods
        registerObject(name: "java", methods: [
            ("ajax", 1, jsAjax),
            ("connect", 1, jsConnect),
            ("base64Encode", 1, jsBase64Encode),
            ("base64Decode", 1, jsBase64Decode),
            ("md5Encode", 1, jsMd5Encode),
            ("hexEncodeToString", 1, jsHexEncode),
            ("hexDecodeToString", 1, jsHexDecode),
            ("encodeURI", 1, jsEncodeURI),
            ("log", 1, jsLog),
            // ... all ~80 functions
        ])

        // Register "cookie" object
        registerObject(name: "cookie", methods: [
            ("getCookie", 2, jsGetCookie),
        ])

        // Register "cache" object
        registerObject(name: "cache", methods: [
            ("get", 1, jsCacheGet),
            ("put", 3, jsCachePut),
        ])
    }
}
```

---

## 9. Porting Notes & Gotchas

### 9.1 Vendored Fuzi Fixes

Two patches needed for the vendored Fuzi sources:

**Fix 1: CFString on Linux (Document.swift)**
Already patched with `#if canImport(CoreFoundation)` guard.
On macOS/iOS, uses `CFStringConvertIANACharSetNameToEncoding`.
On Linux, falls back to manual charset name → `String.Encoding` mapping.

**Fix 2: xmlFree concurrency (Node.swift, Element.swift)**
Swift 6 strict concurrency flags `xmlFree` (a C global function pointer) as unsafe.
Options:
- Add `.enableExperimentalFeature("StrictConcurrency=minimal")` to Fuzi target swiftSettings
- Or wrap calls: replace `xmlFree(ptr)` with `ptr?.deallocate()`
- Or use `nonisolated(unsafe)` annotation

### 9.2 Codable: Object-or-String Rule Fields

Legado stores rule objects as either JSON objects or JSON strings within BookSource JSON.
Example — both are valid:
```json
{"ruleSearch": {"bookList": "div.item", "name": "h3"}}
{"ruleSearch": "{\"bookList\":\"div.item\",\"name\":\"h3\"}"}
```

Use a helper:
```swift
func decodeRuleField<T: Decodable>(_ type: T.Type,
                                    from container: KeyedDecodingContainer<CodingKeys>,
                                    forKey key: CodingKeys) -> T? {
    if let obj = try? container.decode(T.self, forKey: key) { return obj }
    if let str = try? container.decode(String.self, forKey: key),
       let data = str.data(using: .utf8) {
        return try? JSONDecoder().decode(T.self, from: data)
    }
    return nil
}
```

### 9.3 CSS Selector `@` Syntax

Legado extends CSS selectors with `@attr` suffix. SwiftSoup doesn't support this natively.
Split the rule at the last `@` to separate the CSS selector from the attribute name.
Handle special attrs (`@text`, `@textNodes`, `@html`, `@outerHtml`, `@src`, `@href`, `@tag`).

### 9.4 Rule Chaining Semantics

- `&&` — sequential chain: result of rule1 becomes input for rule2
- `||` — fallback/OR: try rule1, if empty/null try rule2
- `%%` — parallel: used in getElements for multi-field extraction from same container

These are split by `RuleAnalyzer.splitRule()` before being processed.

### 9.5 Content Type Detection

AnalyzeRule auto-detects whether content is HTML or JSON:
```swift
var isJSON: Bool {
    guard let str = content as? String else { return false }
    let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.hasPrefix("{") || trimmed.hasPrefix("[")
}
```
This affects default mode: JSON content defaults to `.json` mode, HTML defaults to `.css`.

### 9.6 URL Resolution

Many rules return relative URLs. Always resolve against the base URL:
```swift
func resolveURL(_ url: String, base: String) -> String {
    guard !url.hasPrefix("http://") && !url.hasPrefix("https://") else { return url }
    guard let baseURL = URL(string: base),
          let resolved = URL(string: url, relativeTo: baseURL) else { return url }
    return resolved.absoluteString
}
```

### 9.7 Encoding Detection

Legado detects response encoding from:
1. HTTP Content-Type header charset
2. HTML `<meta charset="...">` tag
3. HTML `<meta http-equiv="Content-Type" content="...; charset=...">` tag
4. Default: UTF-8

Implement in `StrResponse` or a utility function.

### 9.8 Rate Limiting

`concurrentRate` format: `"count/periodMs"` (e.g., `"1/1000"` = 1 request per second).
Implement as a token bucket or simple delay per source domain.

### 9.9 Platform Conditionals

```swift
// HTTP client
#if canImport(FoundationNetworking)
// Linux: URLSession exists but limited, use AsyncHTTPClient
import AsyncHTTPClient
#else
// Apple: use URLSession
#endif

// Storage
#if canImport(GRDB)
import GRDB
// Use GRDBStorage
#endif
```

### 9.10 Swift 6 Concurrency Checklist

- All models: `Sendable` (structs with Codable fields are auto-Sendable)
- `JSEngine`: `actor` (QuickJS is single-threaded)
- `WebBookEngine`: `actor`
- `RssEngine`: `actor`
- `CookieStore`: `actor`
- `CacheManager`: `actor`
- `AnalyzeRule`: NOT an actor — instantiated per-operation within actor contexts
- `HTTPClientProtocol`: `Sendable` protocol, implementations must be `Sendable`

### 9.11 Testing Strategy

1. **Codable round-trip**: Decode real BookSource JSON → re-encode → decode again → compare fields
2. **Analyzer unit tests**: Fixed HTML/JSON fixtures → apply rule → verify output
3. **Rule parsing tests**: Known rule strings → expected SourceRule list
4. **JS engine tests**: Evaluate scripts, verify return values and side effects
5. **Integration tests**: Mock HTTP → WebBookEngine.searchBooks() → verify SearchBook results
6. **Fixture sources**: Use real Legado book sources from https://legado.aoaostar.com/ for testing
