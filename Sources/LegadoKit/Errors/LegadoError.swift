public enum LegadoError: Error, Sendable {
    case emptyContent(url: String)
    case emptyToc(bookUrl: String)
    case sourceNotFound(url: String)
    case networkError(underlying: any Error)
    case jsError(message: String)
    case ruleParseError(rule: String, detail: String)
    case decodingError(detail: String)
    case timeout
    case cancelled
    case invalidData
}
