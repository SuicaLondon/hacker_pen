import Foundation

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
        guard let code = isHexadecimal ? UInt32(digits.dropFirst(), radix: 16) : UInt32(digits, radix: 10) else { return nil }
        // Unicode has nothing to see here, and old pages mean the characters of Windows.
        if 0x80...0x9F ~= code, let text = String(bytes: [UInt8(code)], encoding: .windowsCP1252) { return text.first }
        return Unicode.Scalar(code).map(Character.init)
    }

    private static let named: [String: Character] = {
        let characters: [String: Character] = [
            "amp": "&", "apos": "'", "gt": ">", "lt": "<", "nbsp": " ", "quot": "\"",
            "acute": "´", "bdquo": "„", "bull": "•", "cent": "¢", "copy": "©", "dagger": "†", "deg": "°", "emsp": " ", "ensp": " ",
            "euro": "€", "frac12": "½", "frac14": "¼", "frac34": "¾", "hellip": "…", "iexcl": "¡", "iquest": "¿", "laquo": "«",
            "ldquo": "“", "lsaquo": "‹", "lsquo": "‘", "mdash": "—", "micro": "µ", "middot": "·", "minus": "−", "ndash": "–",
            "ordf": "ª", "ordm": "º", "para": "¶", "permil": "‰", "plusmn": "±", "pound": "£", "raquo": "»", "rarr": "→",
            "rdquo": "”", "reg": "®", "rsaquo": "›", "rsquo": "’", "sbquo": "‚", "sect": "§", "sup2": "²", "sup3": "³",
            "thinsp": " ", "trade": "™", "yen": "¥",
            "OElig": "Œ", "Scaron": "Š", "Yuml": "Ÿ", "oelig": "œ", "scaron": "š", "shy": "\u{AD}", "zwj": "\u{200D}", "zwnj": "\u{200C}",
        ]
        let letters = zip(namedLetters.split(separator: " "), UInt8(0xC0)...0xFF).map { (String($0), Character(Unicode.Scalar($1))) }
        return characters.merging(letters) { first, _ in first }
    }()

    /// From U+00C0 to U+00FF, in the order of Unicode.
    private static let namedLetters = """
        Agrave Aacute Acirc Atilde Auml Aring AElig Ccedil Egrave Eacute Ecirc Euml Igrave Iacute Icirc Iuml \
        ETH Ntilde Ograve Oacute Ocirc Otilde Ouml times Oslash Ugrave Uacute Ucirc Uuml Yacute THORN szlig \
        agrave aacute acirc atilde auml aring aelig ccedil egrave eacute ecirc euml igrave iacute icirc iuml \
        eth ntilde ograve oacute ocirc otilde ouml divide oslash ugrave uacute ucirc uuml yacute thorn yuml
        """
}
