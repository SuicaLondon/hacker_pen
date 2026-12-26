import Foundation

extension String {
    /// Reads a web page in the encoding that its server or the page itself names.
    init(page data: Data, encodingName: String?) {
        self = Self.decoded(data, encodingName: encodingName)
    }

    private static func decoded(_ data: Data, encodingName: String?) -> String {
        if encodingName == nil, let text = String(data: data, encoding: .utf8) { return text }

        if let name = encodingName ?? declaredEncodingName(in: data) {
            var encoding = CFStringConvertIANACharSetNameToEncoding(name as CFString)
            // Old pages name the first and mean the second, so browsers read them like this too.
            if encoding == CFStringBuiltInEncodings.isoLatin1.rawValue { encoding = CFStringBuiltInEncodings.windowsLatin1.rawValue }
            if encoding != kCFStringEncodingInvalidId {
                let encoding = CFStringConvertEncodingToNSStringEncoding(encoding)
                if let text = String(data: data, encoding: String.Encoding(rawValue: encoding)) ?? String(data: data, encoding: .utf8) {
                    return text
                }
                // An unusual or damaged character must not cost all the others.
                var text: NSString?
                NSString.stringEncoding(
                    for: data,
                    encodingOptions: [.suggestedEncodingsKey: [encoding], .useOnlySuggestedEncodingsKey: true],
                    convertedString: &text,
                    usedLossyConversion: nil
                )
                if let text { return text as String }
            }
        }
        return String(decoding: data, as: UTF8.self)
    }

    /// Old pages often name their encoding only at the start of the document.
    private static func declaredEncodingName(in data: Data) -> String? {
        String(decoding: data.prefix(1_024), as: UTF8.self)
            .firstMatch(of: /charset\s*=\s*["']?([\w\-]+)/.ignoresCase())
            .map { String($0.1) }
    }
}
