import Foundation

enum Lang { case th, en }

/// Maps between a US-QWERTY keyboard and the Thai Kedmanee layout, key for key.
enum LayoutMap {
    // Unshifted rows (number, QWERTY, ASDF, ZXCV) followed by their shifted versions.
    private static let usKeys = Array("`1234567890-=qwertyuiop[]\\asdfghjkl;'zxcvbnm,./~!@#$%^&*()_+QWERTYUIOP{}|ASDFGHJKL:\"ZXCVBNM<>?".unicodeScalars)
    private static let thKeys = Array("_ๅ/-ภถุึคตจขชๆไำพะัีรนยบลฃฟหกดเ้่าสวงผปแอิืทมใฝ%+๑๒๓๔ู฿๕๖๗๘๙๐\"ฎฑธํ๊ณฯญฐ,ฅฤฆฏโฌ็๋ษศซ.()ฉฮฺ์?ฒฬฦ".unicodeScalars)

    static let enToTh: [Unicode.Scalar: Unicode.Scalar] = Dictionary(uniqueKeysWithValues: zip(usKeys, thKeys))
    static let thToEn: [Unicode.Scalar: Unicode.Scalar] = Dictionary(uniqueKeysWithValues: zip(thKeys, usKeys))

    static var tablesAreConsistent: Bool { usKeys.count == thKeys.count && enToTh.count == usKeys.count && thToEn.count == thKeys.count }

    static func isThai(_ s: Unicode.Scalar) -> Bool { (0x0E00...0x0E7F).contains(s.value) }
    static func isASCIILetter(_ s: Unicode.Scalar) -> Bool { (0x41...0x5A).contains(s.value) || (0x61...0x7A).contains(s.value) }

    static func toThai(_ s: String) -> String {
        var out = String.UnicodeScalarView()
        for u in s.unicodeScalars { out.append(enToTh[u] ?? u) }
        return String(out)
    }

    static func toEnglish(_ s: String) -> String {
        var out = String.UnicodeScalarView()
        for u in s.unicodeScalars { out.append(thToEn[u] ?? u) }
        return String(out)
    }

    /// Converts free text. Each whitespace-separated chunk is converted on its own,
    /// in the direction of its dominant script. Returns the text and the language it ended up in.
    static func autoConvert(_ s: String) -> (text: String, target: Lang?) {
        var out = String.UnicodeScalarView()
        var run = String.UnicodeScalarView()
        var thChunks = 0, enChunks = 0

        func flush() {
            guard !run.isEmpty else { return }
            let th = run.filter { isThai($0) }.count
            let en = run.filter { isASCIILetter($0) }.count
            if th > 0 && th >= en {
                out.append(contentsOf: toEnglish(String(run)).unicodeScalars); thChunks += 1
            } else if en > 0 {
                out.append(contentsOf: toThai(String(run)).unicodeScalars); enChunks += 1
            } else {
                out.append(contentsOf: run)
            }
            run.removeAll()
        }
        for u in s.unicodeScalars {
            if CharacterSet.whitespacesAndNewlines.contains(u) { flush(); out.append(u) } else { run.append(u) }
        }
        flush()
        let target: Lang? = (thChunks == 0 && enChunks == 0) ? nil : (thChunks >= enChunks ? .en : .th)
        return (String(out), target)
    }
}
