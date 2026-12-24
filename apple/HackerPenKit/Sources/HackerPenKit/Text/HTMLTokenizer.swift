import Foundation

/// Splits HTML into tags and decoded text. It is forgiving, like a browser: broken markup never fails.
struct HTMLTokenizer: Sequence, IteratorProtocol {
    enum Token: Hashable {
        case text(String)
        case startTag(String, attributes: [String: String])
        case endTag(String)
    }

    private let bytes: [UInt8]
    private var index = 0
    /// Set inside `<script>` and `<style>`, whose content is not HTML.
    private var rawTextElement: String?

    init(_ html: String) {
        bytes = Array(html.utf8)
    }

    mutating func next() -> Token? {
        while index < bytes.count {
            if let element = rawTextElement {
                skipRawText(of: element)
                rawTextElement = nil
                continue
            }
            guard startsMarkup(at: index) else { return .text(readText()) }
            if let token = readMarkup() { return token }
        }
        return nil
    }

    private func startsMarkup(at position: Int) -> Bool {
        guard bytes[position] == UInt8(ascii: "<"), position + 1 < bytes.count else { return false }
        let following = bytes[position + 1]
        return following.isLetter || following == UInt8(ascii: "/") || following == UInt8(ascii: "!") || following == UInt8(ascii: "?")
    }

    private mutating func readText() -> String {
        let start = index
        index += 1
        while index < bytes.count, !startsMarkup(at: index) { index += 1 }
        return HTMLEntities.decode(String(decoding: bytes[start..<index], as: UTF8.self))
    }

    /// Reads a tag. Returns `nil` for markup without meaning here, such as comments.
    private mutating func readMarkup() -> Token? {
        if hasPrefix("<!--", at: index) {
            index = position(of: "-->", from: index + 4).map { $0 + 3 } ?? bytes.count
            return nil
        }

        index += 1
        let isEndTag = bytes[index] == UInt8(ascii: "/")
        if isEndTag { index += 1 }
        guard index < bytes.count, bytes[index].isLetter else {
            skipToTagEnd()
            return nil
        }

        let name = readName { $0.isSpace || $0 == UInt8(ascii: ">") || $0 == UInt8(ascii: "/") }
        let attributes = readAttributes()
        if isEndTag { return .endTag(name) }
        if name == "script" || name == "style" { rawTextElement = name }
        return .startTag(name, attributes: attributes)
    }

    private mutating func readName(until isEnd: (UInt8) -> Bool) -> String {
        let start = index
        while index < bytes.count, !isEnd(bytes[index]) { index += 1 }
        return String(decoding: bytes[start..<index], as: UTF8.self).lowercased()
    }

    /// Reads up to and including the closing `>`.
    private mutating func readAttributes() -> [String: String] {
        var attributes: [String: String] = [:]
        while index < bytes.count {
            let byte = bytes[index]
            if byte == UInt8(ascii: ">") {
                index += 1
                break
            }
            if byte.isSpace || byte == UInt8(ascii: "/") || byte == UInt8(ascii: "=") {
                index += 1
                continue
            }
            let name = readName { $0.isSpace || $0 == UInt8(ascii: ">") || $0 == UInt8(ascii: "/") || $0 == UInt8(ascii: "=") }
            skipSpaces()
            guard index < bytes.count, bytes[index] == UInt8(ascii: "=") else {
                attributes[name] = ""
                continue
            }
            index += 1
            skipSpaces()
            attributes[name] = readAttributeValue()
        }
        return attributes
    }

    private mutating func readAttributeValue() -> String {
        guard index < bytes.count else { return "" }
        let quote = bytes[index]
        let isQuoted = quote == UInt8(ascii: "\"") || quote == UInt8(ascii: "'")
        if isQuoted { index += 1 }

        let start = index
        while index < bytes.count {
            let byte = bytes[index]
            if isQuoted ? byte == quote : (byte.isSpace || byte == UInt8(ascii: ">")) { break }
            index += 1
        }
        let value = String(decoding: bytes[start..<index], as: UTF8.self)
        if isQuoted, index < bytes.count { index += 1 }
        return HTMLEntities.decode(value)
    }

    private mutating func skipSpaces() {
        while index < bytes.count, bytes[index].isSpace { index += 1 }
    }

    private mutating func skipToTagEnd() {
        while index < bytes.count, bytes[index] != UInt8(ascii: ">") { index += 1 }
        index = Swift.min(index + 1, bytes.count)
    }

    private mutating func skipRawText(of element: String) {
        while index < bytes.count {
            if bytes[index] == UInt8(ascii: "<"), hasPrefix("</\(element)", at: index) { return }
            index += 1
        }
    }

    /// Compares ASCII without case. `text` must be lowercase.
    private func hasPrefix(_ text: String, at position: Int) -> Bool {
        let expected = text.utf8
        guard position + expected.count <= bytes.count else { return false }
        return zip(bytes[position...], expected).allSatisfy { $0.lowercased == $1 }
    }

    private func position(of text: String, from start: Int) -> Int? {
        guard start < bytes.count else { return nil }
        return (start..<bytes.count).first { hasPrefix(text, at: $0) }
    }
}

private extension UInt8 {
    var lowercased: UInt8 { (0x41...0x5A).contains(self) ? self + 0x20 : self }
    var isLetter: Bool { (0x61...0x7A).contains(lowercased) }
    var isSpace: Bool { self == 0x20 || (0x09...0x0D).contains(self) }
}
