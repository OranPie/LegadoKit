# LegadoKit — Implementation Plan & Current Status

## What is LegadoKit

A headless Swift Package porting Legado's (gedoor/legado) core engine for iOS, watchOS, macOS, tvOS, and Linux.
No UI — just book source parsing, searching, and content fetching.

## Why

Legado is Android-only. LegadoKit brings its powerful rule-based book source engine to Apple platforms
as a reusable Swift Package, with full compatibility with existing Legado BookSource JSON files.

---

## Dependencies

| Package | Purpose | Notes |
|---------|---------|-------|
| [SwiftSoup](https://github.com/scinfu/SwiftSoup) | HTML/CSS selector parsing | All platforms, watchOS OK |
| [Fuzi](https://github.com/cezheng/Fuzi) | XPath via libxml2 | **Vendor sources** — needs Linux fixes (CFString, Swift 6) |
| [Sextant](https://github.com/KittyMac/Sextant) | JSONPath (Jayway port) | `KittyMac/Sextant` (NOT 21GramConsulting) |
| [CryptoSwift](https://github.com/krzyzanowskim/CryptoSwift) | MD5, AES, Base64 | All platforms |
| [GRDB.swift](https://github.com/groue/GRDB.swift) | SQLite storage | Apple only; Linux uses `StorageProtocol` |
| [async-http-client](https://github.com/swift-server/async-http-client) | HTTP client | Linux only |
| QuickJS (vendored C) | JavaScript engine | Replaces JavaScriptCore for watchOS/Linux |

## Key Decision: QuickJS over JavaScriptCore

JavaScriptCore is unavailable on watchOS. QuickJS is a full ES2023 JS engine in pure C (~210KB),
with zero external dependencies. We vendor the C sources as an SPM C target (`CQuickJS`).

---

## Package.swift

```swift
// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LegadoKit",
    platforms: [.iOS(.v16), .watchOS(.v9), .macOS(.v13), .tvOS(.v16)],
    products: [
        .library(name: "LegadoKit", targets: ["LegadoKit"]),
    ],
    dependencies: [
        .package(url: "https://github.com/scinfu/SwiftSoup.git", from: "2.7.0"),
        .package(url: "https://github.com/KittyMac/Sextant.git", from: "0.4.0"),
        .package(url: "https://github.com/krzyzanowskim/CryptoSwift.git", from: "1.8.0"),
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "7.0.0"),
        .package(url: "https://github.com/swift-server/async-http-client.git", from: "1.21.0"),
    ],
    targets: [
        .systemLibrary(
            name: "Clibxml2",
            path: "Sources/Clibxml2",
            pkgConfig: "libxml-2.0",
            providers: [.apt(["libxml2-dev"]), .brew(["libxml2"])]
        ),
        .target(
            name: "Fuzi",
            dependencies: ["Clibxml2"],
            path: "Sources/Fuzi",
            swiftSettings: [.unsafeFlags(["-suppress-warnings"])]
        ),
        .target(
            name: "CQuickJS",
            path: "Sources/CQuickJS",
            publicHeadersPath: "include",
            cSettings: [
                .define("CONFIG_VERSION", to: "\"2025-04-26\""),
                .define("_GNU_SOURCE", .when(platforms: [.linux])),
                .unsafeFlags(["-w"]),
            ]
        ),
        .target(
            name: "LegadoKit",
            dependencies: [
                "CQuickJS", "Fuzi", "SwiftSoup", "Sextant", "CryptoSwift",
                .product(name: "GRDB", package: "GRDB.swift",
                         condition: .when(platforms: [.iOS, .macOS, .tvOS, .watchOS])),
                .product(name: "AsyncHTTPClient", package: "async-http-client",
                         condition: .when(platforms: [.linux])),
            ]
        ),
        .testTarget(
            name: "LegadoKitTests",
            dependencies: ["LegadoKit"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
```

---

## Directory Layout

```
Sources/
  Clibxml2/
    module.modulemap                # system library for libxml2
  CQuickJS/
    include/quickjs.h, quickjs-libc.h
    quickjs.c, libregexp.c, libunicode.c, cutils.c, dtoa.c, ...
  Fuzi/                             # vendored from cezheng/Fuzi (7 files)
    Document.swift, Element.swift, Error.swift, Helpers.swift,
    Node.swift, NodeSet.swift, Queryable.swift
  LegadoKit/
    Models/
      BookSource.swift              # Codable, all nested rule types
      Book.swift
      SearchBook.swift
      BookChapter.swift
      RssSource.swift
      RssArticle.swift
      Rules/
        SearchRule.swift
        BookInfoRule.swift
        TocRule.swift
        ContentRule.swift
        ExploreRule.swift
    Protocols/
      RuleDataProtocol.swift
      BaseBookProtocol.swift
      BaseSourceProtocol.swift
    Engine/
      AnalyzeRule.swift             # core dispatcher: CSS/XPath/JSON/Regex/JS
      AnalyzeUrl.swift              # URL construction, variable substitution
      RuleAnalyzer.swift            # rule string splitting (&&, ||, %%)
      SourceRule.swift              # parsed rule segment + RuleMode enum
      Analyzers/
        AnalyzeByCSS.swift          # SwiftSoup
        AnalyzeByXPath.swift        # Fuzi
        AnalyzeByJSONPath.swift     # Sextant
        AnalyzeByRegex.swift        # Foundation.Regex
    JavaScript/
      JSEngine.swift                # QuickJS wrapper (actor)
      JSValue.swift                 # Swift <-> QuickJS bridging
      JsExtensions.swift            # ~80 functions exposed to JS
    WebBook/
      WebBookEngine.swift           # search/bookInfo/chapterList/content
      BookListParser.swift
      BookInfoParser.swift
      ChapterListParser.swift
      ContentParser.swift
    Rss/
      RssEngine.swift               # getArticles/getContent
      RssParserDefault.swift        # standard RSS/Atom XML
      RssParserByRule.swift         # rule-based RSS
    Network/
      HTTPClientProtocol.swift
      URLSessionHTTPClient.swift    # Apple platforms
      AsyncHTTPClientAdapter.swift  # Linux
      StrResponse.swift
      CookieStore.swift             # actor
    Storage/
      StorageProtocol.swift         # abstract DB interface
      GRDBStorage.swift             # #if canImport(GRDB)
      CacheManager.swift            # actor, in-memory KV
    Utilities/
      StringUtils.swift
      NetworkUtils.swift
      EncoderUtils.swift
      HtmlFormatter.swift
    Errors/
      LegadoError.swift
Tests/
  LegadoKitTests/
    Fixtures/
      sample_source.json
      sample_rss_source.json
      sample_html.html
    Models/
      BookSourceCodableTests.swift
      RssSourceCodableTests.swift
    Engine/
      AnalyzeRuleTests.swift
      AnalyzeUrlTests.swift
      AnalyzeByCSSTests.swift
      AnalyzeByXPathTests.swift
      AnalyzeByJSONPathTests.swift
      RuleAnalyzerTests.swift
    JavaScript/
      JSEngineTests.swift
      JsExtensionsTests.swift
    WebBook/
      WebBookEngineTests.swift
    Rss/
      RssParserTests.swift
```

---

## Public API Surface

### WebBookEngine (actor)
```swift
public actor WebBookEngine {
    public init(httpClient: HTTPClientProtocol? = nil, storage: StorageProtocol? = nil)
    public func searchBooks(source: BookSource, keyword: String, page: Int) async throws -> [SearchBook]
    public func getBookInfo(source: BookSource, book: Book) async throws -> Book
    public func getChapterList(source: BookSource, book: Book) async throws -> [BookChapter]
    public func getContent(source: BookSource, book: Book, chapter: BookChapter) async throws -> String
    public func exploreBooks(source: BookSource, url: String, page: Int) async throws -> [SearchBook]
}
```

### RssEngine (actor)
```swift
public actor RssEngine {
    public func getArticles(source: RssSource, sortUrl: String?, page: Int) async throws -> ([RssArticle], nextPageUrl: String?)
    public func getContent(source: RssSource, article: RssArticle) async throws -> String
}
```

### JSEngine (actor)
```swift
public actor JSEngine {
    public init()
    public func evaluate(_ script: String, bindings: [String: Any]) throws -> Any
    public func registerFunction(name: String, callback: @escaping ([Any]) -> Any)
}
```

---

## Implementation Phases

### Phase 1: Scaffold + Models ← CURRENT
- [x] Package.swift with all dependencies
- [x] Vendor QuickJS C sources (Sources/CQuickJS/)
- [x] Vendor Fuzi sources (Sources/Fuzi/)
- [x] Clibxml2 system library target
- [ ] Fix vendored Fuzi for Linux (CFString → manual charset mapping) and Swift 6 (xmlFree concurrency)
- [ ] All Codable models (BookSource, Book, SearchBook, BookChapter, RssSource, RssArticle, rules)
- [ ] LegadoError, RuleDataProtocol, BaseBookProtocol, BaseSourceProtocol
- [ ] Codable round-trip tests
- [ ] Verify `swift build` passes

### Phase 2: Analyzers
- RuleAnalyzer, SourceRule + RuleMode
- AnalyzeByCSS (SwiftSoup), AnalyzeByXPath (Fuzi), AnalyzeByJSONPath (Sextant), AnalyzeByRegex
- Unit tests per analyzer

### Phase 3: JavaScript Engine
- JSEngine actor wrapping QuickJS C API
- JSValue bridging
- JsExtensions (ajax, base64, md5, cookie, cache, log, etc.)

### Phase 4: Rule Engine Core
- AnalyzeRule (dispatcher, splitSourceRule, getString, getElements)
- AnalyzeUrl (URL construction, variable substitution, JS execution, option parsing)

### Phase 5: Network Layer
- HTTPClientProtocol + URLSessionHTTPClient + AsyncHTTPClientAdapter
- CookieStore, CacheManager, StrResponse

### Phase 6: WebBook + RSS Engines
- BookListParser, BookInfoParser, ChapterListParser, ContentParser
- WebBookEngine orchestrator
- RssParserDefault, RssParserByRule, RssEngine

### Phase 7: Storage Layer
- StorageProtocol + GRDBStorage (Apple platforms)
- Database migrations

---

## Known Issues to Fix on macOS

### Vendored Fuzi needs two patches:

1. **Document.swift:35-49** — `CFString` APIs: already patched with `#if canImport(CoreFoundation)` guard
   and manual charset mapping fallback for Linux. On macOS this should just work.

2. **Node.swift:129, Element.swift** — `xmlFree` concurrency error in Swift 6:
   Replace `xmlFree(key)` with a wrapper or use `nonisolated(unsafe)`.
   Quick fix: wrap xmlFree calls:
   ```swift
   // Add to Helpers.swift:
   @inline(__always)
   func xmlFreeString(_ ptr: UnsafeMutablePointer<xmlChar>?) {
       ptr?.deallocate()
   }
   ```
   Then replace `xmlFree(key)` → `xmlFreeString(key)` in Node.swift and Element.swift.

   **Or** simpler: add to Fuzi target swiftSettings:
   ```swift
   .enableExperimentalFeature("StrictConcurrency=minimal")
   ```

---

## Reference Files (Legado Kotlin)

Key files to reference during implementation:

- `legado-ref/app/src/main/java/io/legado/app/data/entities/BookSource.kt`
- `legado-ref/app/src/main/java/io/legado/app/data/entities/Book.kt`
- `legado-ref/app/src/main/java/io/legado/app/data/entities/BookChapter.kt`
- `legado-ref/app/src/main/java/io/legado/app/data/entities/SearchBook.kt`
- `legado-ref/app/src/main/java/io/legado/app/data/entities/RssSource.kt`
- `legado-ref/app/src/main/java/io/legado/app/data/entities/RssArticle.kt`
- `legado-ref/app/src/main/java/io/legado/app/model/analyzeRule/AnalyzeRule.kt`
- `legado-ref/app/src/main/java/io/legado/app/model/analyzeRule/AnalyzeUrl.kt`
- `legado-ref/app/src/main/java/io/legado/app/model/analyzeRule/RuleAnalyzer.kt`
- `legado-ref/app/src/main/java/io/legado/app/model/webBook/WebBook.kt`
- `legado-ref/app/src/main/java/io/legado/app/model/rss/Rss.kt`
- `legado-ref/app/src/main/java/io/legado/app/help/JsExtensions.kt`

---

## Kotlin → Swift Mapping

| Legado (Kotlin) | LegadoKit (Swift) |
|---|---|
| Rhino JS engine | QuickJS (vendored C) |
| JSoup (HTML/CSS) | SwiftSoup |
| XPath (seimicrawler) | Fuzi (vendored) |
| JSONPath (jayway) | Sextant (KittyMac) |
| OkHttp | URLSession / AsyncHTTPClient |
| Room (SQLite ORM) | GRDB.swift |
| Coroutines | async/await + actors |
| Gson | Codable |
