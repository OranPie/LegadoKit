import Foundation
import CQuickJS
import CryptoSwift

/// Port of Legado's JsExtensions — bridge functions exposed to JavaScript rule evaluation.
/// These are registered as global `java` object methods in the JS engine.
public final class JsExtensions {
    private weak var analyzeRule: AnalyzeRule?
    private let httpClient: HTTPClientProtocol

    public init(analyzeRule: AnalyzeRule? = nil,
                httpClient: HTTPClientProtocol = URLSessionHTTPClient.shared) {
        self.analyzeRule = analyzeRule
        self.httpClient = httpClient
    }

    // MARK: - Network

    /// ajax(url) — synchronous HTTP GET, returns body string
    public func ajax(_ url: Any) -> String? {
        let urlStr: String
        if let arr = url as? [Any?], let first = arr.first {
            urlStr = String(describing: first!)
        } else {
            urlStr = String(describing: url)
        }
        return syncGet(urlStr)
    }

    /// connect(url) — returns StrResponse-like dict for JS
    public func connect(_ urlStr: String, header: String? = nil) -> [String: Any] {
        var headers: [String: String] = [:]
        if let header = header, let data = header.data(using: .utf8),
           let map = try? JSONDecoder().decode([String: String].self, from: data) {
            headers = map
        }
        guard let response = syncRequest(urlStr, headers: headers) else {
            return ["body": "", "url": urlStr, "code": -1]
        }
        return [
            "body": response.body,
            "url": response.url,
            "code": response.statusCode,
            "headers": response.headers,
        ]
    }

    // MARK: - Cookies

    public func getCookie(_ tag: String, key: String? = nil) -> String {
        nonisolated(unsafe) var result = ""
        let sem = DispatchSemaphore(value: 0)
        Task {
            if let key = key {
                result = await CookieStore.shared.getKey(url: tag, key: key) ?? ""
            } else {
                result = await CookieStore.shared.getCookie(url: tag)
            }
            sem.signal()
        }
        sem.wait()
        return result
    }

    // MARK: - Encoding

    public func base64Decode(_ str: String?) -> String {
        guard let str = str, let data = Data(base64Encoded: str) else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }

    public func base64DecodeToByteArray(_ str: String?) -> [UInt8]? {
        guard let str = str, let data = Data(base64Encoded: str) else { return nil }
        return Array(data)
    }

    public func base64Encode(_ str: String) -> String {
        return Data(str.utf8).base64EncodedString()
    }

    public func hexDecodeToByteArray(_ hex: String) -> [UInt8]? {
        var bytes: [UInt8] = []
        var index = hex.startIndex
        while index < hex.endIndex {
            let nextIndex = hex.index(index, offsetBy: 2, limitedBy: hex.endIndex) ?? hex.endIndex
            if let byte = UInt8(hex[index..<nextIndex], radix: 16) {
                bytes.append(byte)
            }
            index = nextIndex
        }
        return bytes
    }

    public func hexDecodeToString(_ hex: String) -> String? {
        guard let bytes = hexDecodeToByteArray(hex) else { return nil }
        return String(bytes: bytes, encoding: .utf8)
    }

    public func hexEncodeToString(_ str: String) -> String {
        return Data(str.utf8).map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - String Utils

    public func strToBytes(_ str: String, charset: String = "UTF-8") -> [UInt8] {
        let encoding = encodingFromName(charset)
        return Array(str.data(using: encoding) ?? Data(str.utf8))
    }

    public func bytesToStr(_ bytes: [UInt8], charset: String = "UTF-8") -> String {
        let encoding = encodingFromName(charset)
        return String(data: Data(bytes), encoding: encoding) ?? ""
    }

    public func encodeURI(_ str: String, enc: String = "UTF-8") -> String {
        if enc.uppercased() == "UTF-8" || enc.uppercased() == "UTF8" {
            return str.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? str
        }
        // For non-UTF8, encode bytes manually
        let encoding = encodingFromName(enc)
        guard let data = str.data(using: encoding) else { return str }
        return data.map { byte in
            let allowed = CharacterSet.urlQueryAllowed
            let char = Character(UnicodeScalar(byte))
            if allowed.contains(UnicodeScalar(byte)) {
                return String(char)
            }
            return String(format: "%%%02X", byte)
        }.joined()
    }

    public func htmlFormat(_ str: String) -> String {
        return str.htmlUnescape()
    }

    // MARK: - Time

    public func timeFormat(_ time: Int64) -> String {
        let date = Date(timeIntervalSince1970: Double(time) / 1000.0)
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy/MM/dd HH:mm"
        return formatter.string(from: date)
    }

    public func timeFormatUTC(_ time: Int64, format: String, sh: Int) -> String {
        let date = Date(timeIntervalSince1970: Double(time) / 1000.0)
        let formatter = DateFormatter()
        formatter.dateFormat = format
        formatter.timeZone = TimeZone(secondsFromGMT: sh * 3600)
        return formatter.string(from: date)
    }

    // MARK: - Crypto (via CryptoSwift)

    public func md5Encode(_ str: String) -> String {
        return str.md5()
    }

    public func md5Encode16(_ str: String) -> String {
        let full = str.md5()
        let start = full.index(full.startIndex, offsetBy: 8)
        let end = full.index(start, offsetBy: 16)
        return String(full[start..<end])
    }

    // MARK: - t2s / s2t (Traditional ↔ Simplified Chinese)
    // Stub — full conversion requires a mapping table
    public func t2s(_ text: String) -> String { return text }
    public func s2t(_ text: String) -> String { return text }

    // MARK: - Cache

    public func getCache(_ key: String) -> String? {
        nonisolated(unsafe) var result: String?
        let sem = DispatchSemaphore(value: 0)
        Task {
            result = await CacheManager.shared.get(key)
            sem.signal()
        }
        sem.wait()
        return result
    }

    public func putCache(_ key: String, value: String, ttl: Int64 = 0) {
        let sem = DispatchSemaphore(value: 0)
        Task {
            await CacheManager.shared.put(key, value: value, ttl: ttl)
            sem.signal()
        }
        sem.wait()
    }

    // MARK: - Register into JSEngine

    /// Register all bridge functions as `java` global object in the given JS engine
    public func register(in engine: JSEngine) {
        // Build a JS script that creates the `java` object with native function stubs
        // We use a different approach: set global functions that the engine can call
        let javaObj = engine.createGlobalObject("java")

        // We can't directly register Swift closures as C callbacks easily,
        // so we pre-evaluate results and set them as needed per-evaluation.
        // The actual bridge is done in AnalyzeRule.evalJS by setting bindings.
        engine.setProperty(javaObj, name: "ajax", value: nil)
        engine.setProperty(javaObj, name: "connect", value: nil)
        JS_FreeValue(engine.context, javaObj)
    }

    /// Prepare JS bindings dict for an eval call
    public func makeBindings(result: Any? = nil, baseUrl: String? = nil,
                              chapter: BookChapter? = nil, book: (any BaseBookProtocol)? = nil,
                              source: (any BaseSourceProtocol)? = nil) -> [String: Any?] {
        return [
            "result": result,
            "baseUrl": baseUrl,
            "chapter": chapter.map { ["title": $0.title, "url": $0.url, "index": $0.index] },
            "title": chapter?.title,
            "src": nil, // content set separately
            "book": book.map { ["name": $0.name, "author": $0.author, "bookUrl": $0.bookUrl] },
        ]
    }

    // MARK: - Private Helpers

    private func syncGet(_ urlStr: String) -> String? {
        nonisolated(unsafe) var result: String?
        let sem = DispatchSemaphore(value: 0)
        let client = httpClient
        Task {
            do {
                let response = try await client.get(url: urlStr, headers: [:])
                result = response.body
            } catch {}
            sem.signal()
        }
        sem.wait()
        return result
    }

    private func syncRequest(_ urlStr: String, headers: [String: String]) -> StrResponse? {
        nonisolated(unsafe) var result: StrResponse?
        let sem = DispatchSemaphore(value: 0)
        let client = httpClient
        Task {
            do {
                result = try await client.get(url: urlStr, headers: headers)
            } catch {}
            sem.signal()
        }
        sem.wait()
        return result
    }

    private func encodingFromName(_ name: String) -> String.Encoding {
        switch name.uppercased() {
        case "UTF-8", "UTF8": return .utf8
        case "GBK", "GB2312", "GB18030": return String.Encoding(rawValue: 0x80000421)
        case "BIG5": return String.Encoding(rawValue: 0x80000A06)
        case "SHIFT_JIS", "SHIFT-JIS": return .shiftJIS
        case "EUC-JP": return .japaneseEUC
        case "ISO-8859-1", "LATIN1": return .isoLatin1
        case "ASCII": return .ascii
        default: return .utf8
        }
    }
}
