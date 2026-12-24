enum HTMLEntities {
    /// Decodes numeric entities and the common named ones. Unknown entities stay as they are.
    static func decode(_ text: String) -> String {
        guard text.utf8.contains(UInt8(ascii: "&")) else { return text }

        var decoded = ""
        decoded.reserveCapacity(text.utf8.count)
        var rest = Substring(text)
        while let ampersand = rest.firstIndex(of: "&") {
            decoded += rest[..<ampersand]
            rest = rest[ampersand...]

            // The longest entity handled here is far shorter than this limit.
            if let end = rest.prefix(12).firstIndex(of: ";"),
               let character = character(named: rest[rest.index(after: ampersand)..<end]) {
                decoded.append(character)
                rest = rest[rest.index(after: end)...]
            } else {
                decoded.append("&")
                rest = rest.dropFirst()
            }
        }
        return decoded + rest
    }

    private static func character(named entity: Substring) -> Character? {
        guard entity.first == "#" else { return named[String(entity)] }
        let digits = entity.dropFirst()
        let isHexadecimal = digits.first == "x" || digits.first == "X"
        let code = isHexadecimal ? UInt32(digits.dropFirst(), radix: 16) : UInt32(digits, radix: 10)
        return code.flatMap(Unicode.Scalar.init).map(Character.init)
    }

    private static let named: [String: Character] = [
        "amp": "&", "apos": "'", "gt": ">", "lt": "<", "nbsp": " ", "quot": "\"",
        "bull": "•", "copy": "©", "deg": "°", "hellip": "…", "laquo": "«", "raquo": "»",
        "ldquo": "“", "rdquo": "”", "lsquo": "‘", "rsquo": "’", "mdash": "—", "ndash": "–",
        "middot": "·", "reg": "®", "times": "×", "trade": "™",
    ]
}
