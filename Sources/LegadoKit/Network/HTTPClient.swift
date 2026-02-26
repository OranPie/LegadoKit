import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// HTTP response wrapper — port of Legado's StrResponse
public struct StrResponse: Sendable {
    public var url: String
    public var body: String
    public var headers: [String: String]
    public var statusCode: Int

    public init(url: String = "", body: String = "", headers: [String: String] = [:], statusCode: Int = 200) {
        self.url = url
        self.body = body
        self.headers = headers
        self.statusCode = statusCode
    }
}

/// HTTP client protocol — abstraction for platform-specific implementations
public protocol HTTPClientProtocol: Sendable {
    func get(url: String, headers: [String: String]) async throws -> StrResponse
    func post(url: String, headers: [String: String], body: String?, contentType: String?) async throws -> StrResponse
    func head(url: String, headers: [String: String]) async throws -> StrResponse
}

/// Default HTTP client using URLSession
public final class URLSessionHTTPClient: HTTPClientProtocol, Sendable {
    public static let shared = URLSessionHTTPClient()

    private init() {}

    public func get(url: String, headers: [String: String] = [:]) async throws -> StrResponse {
        guard let requestURL = URL(string: url) else {
            throw LegadoError.networkError(underlying: URLError(.badURL))
        }
        var request = URLRequest(url: requestURL)
        request.httpMethod = "GET"
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }
        return try await execute(request, url: url)
    }

    public func post(url: String, headers: [String: String] = [:],
                     body: String? = nil, contentType: String? = nil) async throws -> StrResponse {
        guard let requestURL = URL(string: url) else {
            throw LegadoError.networkError(underlying: URLError(.badURL))
        }
        var request = URLRequest(url: requestURL)
        request.httpMethod = "POST"
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }
        if let contentType = contentType {
            request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        }
        if let body = body {
            request.httpBody = body.data(using: .utf8)
        }
        return try await execute(request, url: url)
    }

    public func head(url: String, headers: [String: String] = [:]) async throws -> StrResponse {
        guard let requestURL = URL(string: url) else {
            throw LegadoError.networkError(underlying: URLError(.badURL))
        }
        var request = URLRequest(url: requestURL)
        request.httpMethod = "HEAD"
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }
        return try await execute(request, url: url)
    }

    private func execute(_ request: URLRequest, url: String) async throws -> StrResponse {
        let (data, response) = try await URLSession.shared.data(for: request)
        let httpResponse = response as? HTTPURLResponse
        let statusCode = httpResponse?.statusCode ?? 200
        let headers = (httpResponse?.allHeaderFields as? [String: String]) ?? [:]
        let body = String(data: data, encoding: detectEncoding(data: data, response: httpResponse)) ?? ""
        let finalURL = httpResponse?.url?.absoluteString ?? url
        return StrResponse(url: finalURL, body: body, headers: headers, statusCode: statusCode)
    }

    private func detectEncoding(data: Data, response: HTTPURLResponse?) -> String.Encoding {
        // Check Content-Type header
        if let contentType = response?.value(forHTTPHeaderField: "Content-Type") {
            let lower = contentType.lowercased()
            if lower.contains("charset=gbk") || lower.contains("charset=gb2312") || lower.contains("charset=gb18030") {
                return String.Encoding(rawValue: 0x80000421) // GB18030
            }
            if lower.contains("charset=big5") {
                return String.Encoding(rawValue: 0x80000A06) // Big5
            }
            if lower.contains("charset=euc-jp") {
                return .japaneseEUC
            }
            if lower.contains("charset=shift_jis") || lower.contains("charset=shift-jis") {
                return .shiftJIS
            }
        }
        // Check HTML meta tag
        if let str = String(data: data.prefix(1024), encoding: .ascii) {
            let lower = str.lowercased()
            if lower.contains("charset=gbk") || lower.contains("charset=gb2312") {
                return String.Encoding(rawValue: 0x80000421)
            }
        }
        return .utf8
    }
}
