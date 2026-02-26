import Foundation
import CQuickJS

/// QuickJS JavaScript engine wrapper.
/// NOT thread-safe — callers must serialize access (e.g., via actor or serial queue).
public final class JSEngine: @unchecked Sendable {
    public let runtime: OpaquePointer
    public let context: OpaquePointer

    public init() {
        runtime = JS_NewRuntime()
        context = JS_NewContext(runtime)
        JS_SetMemoryLimit(runtime, 64 * 1024 * 1024)
        JS_SetMaxStackSize(runtime, 1024 * 1024)
    }

    deinit {
        JS_FreeContext(context)
        JS_FreeRuntime(runtime)
    }

    // MARK: - Evaluate

    public func evaluate(_ script: String) throws -> Any? {
        let result = script.withCString { cStr in
            JS_Eval(context, cStr, script.utf8.count, "<eval>",
                    QJS_EVAL_TYPE_GLOBAL())
        }
        if JS_IsException(result) != 0 {
            let msg = getExceptionMessage()
            throw LegadoError.jsError(message: msg)
        }
        defer { JS_FreeValue(context, result) }
        return jsToSwift(result)
    }

    /// Evaluate with bindings set as global variables beforehand
    public func evaluate(_ script: String, bindings: [String: Any?]) throws -> Any? {
        for (key, value) in bindings {
            setGlobal(key, value: value)
        }
        return try evaluate(script)
    }

    // MARK: - Globals

    public func setGlobal(_ name: String, value: Any?) {
        let global = JS_GetGlobalObject(context)
        let jsVal = swiftToJS(value)
        name.withCString { _ = JS_SetPropertyStr(context, global, $0, jsVal) }
        JS_FreeValue(context, global)
    }

    public func getGlobal(_ name: String) -> Any? {
        let global = JS_GetGlobalObject(context)
        let val = name.withCString { JS_GetPropertyStr(context, global, $0) }
        JS_FreeValue(context, global)
        defer { JS_FreeValue(context, val) }
        return jsToSwift(val)
    }

    // MARK: - Register JS Object with Properties

    /// Create a JS object and set it as a global. Returns the JSValue (caller must NOT free it).
    @discardableResult
    public func createGlobalObject(_ name: String) -> JSValue {
        let obj = JS_NewObject(context)
        let global = JS_GetGlobalObject(context)
        // JS_SetPropertyStr takes ownership of obj
        let dup = JS_DupValue(context, obj)
        name.withCString { _ = JS_SetPropertyStr(context, global, $0, dup) }
        JS_FreeValue(context, global)
        return obj
    }

    /// Set a string property on a JS object
    public func setProperty(_ obj: JSValue, name: String, value: Any?) {
        let jsVal = swiftToJS(value)
        name.withCString { _ = JS_SetPropertyStr(context, obj, $0, jsVal) }
    }

    // MARK: - JSValue ↔ Swift Conversion

    public func jsToSwift(_ val: JSValue) -> Any? {
        JSEngine.convertToSwift(context, val)
    }

    public func swiftToJS(_ value: Any?) -> JSValue {
        guard let value = value else { return QJS_NewNull() }
        switch value {
        case let s as String:
            return s.withCString { JS_NewString(context, $0) }
        case let b as Bool:
            return JS_NewBool(context, b ? 1 : 0)
        case let n as Int:
            return JS_NewInt64(context, Int64(n))
        case let n as Int64:
            return JS_NewInt64(context, n)
        case let n as Double:
            return JS_NewFloat64(context, n)
        case let arr as [Any?]:
            let jsArr = JS_NewArray(context)
            for (i, item) in arr.enumerated() {
                let jsItem = swiftToJS(item)
                _ = JS_SetPropertyUint32(context, jsArr, UInt32(i), jsItem)
            }
            return jsArr
        case let dict as [String: Any?]:
            let jsObj = JS_NewObject(context)
            for (key, val) in dict {
                let jsVal = swiftToJS(val)
                key.withCString { _ = JS_SetPropertyStr(context, jsObj, $0, jsVal) }
            }
            return jsObj
        default:
            let str = String(describing: value)
            return str.withCString { JS_NewString(context, $0) }
        }
    }

    // MARK: - Static Conversion (for use in C callbacks)

    public static func convertToSwift(_ ctx: OpaquePointer, _ val: JSValue) -> Any? {
        if JS_IsString(val) != 0 {
            let cStr = JS_ToCString(ctx, val)
            defer { if let cStr = cStr { JS_FreeCString(ctx, cStr) } }
            return cStr.map { String(cString: $0) }
        }
        if JS_IsBool(val) != 0 {
            return JS_ToBool(ctx, val) != 0
        }
        if JS_IsNull(val) != 0 || JS_IsUndefined(val) != 0 {
            return nil
        }
        if JS_IsNumber(val) != 0 {
            var d: Double = 0
            JS_ToFloat64(ctx, &d, val)
            // Return Int for whole numbers
            if d == d.rounded(.towardZero) && abs(d) < Double(Int64.max) {
                return Int(d)
            }
            return d
        }
        if JS_IsArray(ctx, val) != 0 {
            var arr: [Any?] = []
            let lenVal = "length".withCString { JS_GetPropertyStr(ctx, val, $0) }
            var len: Int64 = 0
            JS_ToInt64(ctx, &len, lenVal)
            JS_FreeValue(ctx, lenVal)
            for i in 0..<Int(len) {
                let elem = JS_GetPropertyUint32(ctx, val, UInt32(i))
                arr.append(convertToSwift(ctx, elem))
                JS_FreeValue(ctx, elem)
            }
            return arr
        }
        if JS_IsObject(val) != 0 {
            var dict: [String: Any?] = [:]
            var pTab: UnsafeMutablePointer<JSPropertyEnum>?
            var pLen: UInt32 = 0
            let flags = QJS_GPN_STRING_MASK() | QJS_GPN_ENUM_ONLY()
            if JS_GetOwnPropertyNames(ctx, &pTab, &pLen, val, flags) == 0,
               let tab = pTab {
                for i in 0..<Int(pLen) {
                    let atom = tab[i].atom
                    let keyCStr = JS_AtomToCString(ctx, atom)
                    let key = keyCStr.map { String(cString: $0) } ?? ""
                    if let keyCStr = keyCStr { JS_FreeCString(ctx, keyCStr) }
                    let propVal = JS_GetPropertyInternal(ctx, val, atom, val, 0)
                    dict[key] = convertToSwift(ctx, propVal)
                    JS_FreeValue(ctx, propVal)
                    JS_FreeAtom(ctx, atom)
                }
                js_free(ctx, tab)
            }
            return dict
        }
        return nil
    }

    // MARK: - Helpers

    private func getExceptionMessage() -> String {
        let exception = JS_GetException(context)
        defer { JS_FreeValue(context, exception) }
        let cStr = JS_ToCString(context, exception)
        defer { if let cStr = cStr { JS_FreeCString(context, cStr) } }
        var msg = cStr.map { String(cString: $0) } ?? "Unknown JS error"
        // Try to get stack trace
        let stack = "stack".withCString { JS_GetPropertyStr(context, exception, $0) }
        if JS_IsString(stack) != 0 {
            let stackCStr = JS_ToCString(context, stack)
            if let stackCStr = stackCStr {
                msg += "\n" + String(cString: stackCStr)
                JS_FreeCString(context, stackCStr)
            }
        }
        JS_FreeValue(context, stack)
        return msg
    }
}
