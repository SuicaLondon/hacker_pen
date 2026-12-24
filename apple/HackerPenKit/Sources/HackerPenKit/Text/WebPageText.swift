import Foundation

enum WebPageText {
    /// The readable text of a web page on one line, cut to `limit` characters.
    static func extract(from html: String, limit: Int) -> String {
        // `<head>` is not here because its end tag is optional. Only its title has text.
        let ignoredElements: Set = ["title", "svg", "noscript", "template"]
        var ignoredElement: String?
        var ignoredDepth = 0
        var text = ""
        var length = 0

        for token in HTMLTokenizer(html) {
            switch token {
            case .startTag(let name, _):
                if ignoredElement == name {
                    ignoredDepth += 1
                } else if ignoredElement == nil, ignoredElements.contains(name) {
                    ignoredElement = name
                    ignoredDepth = 1
                }
            case .endTag(let name):
                if ignoredElement == name {
                    ignoredDepth -= 1
                    if ignoredDepth == 0 { ignoredElement = nil }
                }
            case .text(let part):
                guard ignoredElement == nil else { continue }
                for word in part.split(whereSeparator: \.isWhitespace) {
                    if !text.isEmpty { text += " " }
                    text += word
                    length += word.count + 1
                }
                if length > limit { return String(text.prefix(limit)) }
            }
        }
        return text
    }
}
