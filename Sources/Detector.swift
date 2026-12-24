import Cocoa
import CoreServices

struct Correction {
    let text: String
    let target: Lang
}

/// Decides whether a just-typed word looks like it was typed in the wrong layout.
///  - English: macOS spell checker (NSSpellChecker).
///  - Thai: macOS Dictionary (DCSCopyTextDefinition), because the spell checker has no Thai support.
final class Detector {
    static let shared = Detector()

    private var wordCache: [String: Bool] = [:]
    private var validCache: [String: Bool] = [:]

    /// False when the Thai dictionary is not enabled in Dictionary.app.
    lazy var thaiDictAvailable: Bool = thaiWord("สวัสดี") && thaiWord("ขอบคุณ")

    // MARK: English

    func englishValid(_ w: String) -> Bool {
        let r = NSSpellChecker.shared.checkSpelling(of: w, startingAt: 0, language: "en_US",
                                                    wrap: false, inSpellDocumentWithTag: 0, wordCount: nil)
        return r.location == NSNotFound
    }

    // MARK: Thai

    func thaiWord(_ w: String) -> Bool {
        if let c = wordCache[w] { return c }
        let cf = w as NSString as CFString
        let hit = DCSCopyTextDefinition(nil, cf, CFRangeMake(0, CFStringGetLength(cf))) != nil
        if wordCache.count > 20000 { wordCache.removeAll() }
        wordCache[w] = hit
        return hit
    }

    private enum Cls { case c, lead, follow, upper, tone, rep, other }

    private func cls(_ u: Unicode.Scalar) -> Cls {
        switch u.value {
        case 0x0E01...0x0E2E: return .c
        case 0x0E30, 0x0E32, 0x0E33, 0x0E45: return .follow
        case 0x0E31, 0x0E34...0x0E3A, 0x0E47: return .upper
        case 0x0E40...0x0E44: return .lead
        case 0x0E46: return .rep
        case 0x0E48...0x0E4E: return .tone
        default: return .other
        }
    }

    /// Cheap structural check: can these characters form Thai syllables at all?
    func phonotacticsOK(_ sc: [Unicode.Scalar]) -> Bool {
        guard let first = sc.first, [.c, .lead].contains(cls(first)), let last = sc.last, cls(last) != .lead else { return false }
        for i in 1..<max(sc.count, 1) {
            let prev = cls(sc[i - 1]), cur = cls(sc[i])
            switch cur {
            case .c: break
            case .lead: if prev == .lead { return false }
            case .follow: if ![.c, .upper, .tone].contains(prev) { return false }
            case .upper: if prev != .c { return false }
            case .tone: if ![.c, .upper].contains(prev) { return false }
            case .rep: if [.lead, .rep, .other].contains(prev) { return false }
            case .other: return false
            }
            if prev == .lead && cur != .c && cur != .lead { return false }
        }
        return true
    }

    /// True when the text is a Thai word, or splits cleanly into Thai dictionary words.
    func thaiValid(_ s: String) -> Bool {
        if let c = validCache[s] { return c }
        let r = computeThaiValid(s)
        if validCache.count > 5000 { validCache.removeAll() }
        validCache[s] = r
        return r
    }

    private func computeThaiValid(_ s: String) -> Bool {
        let sc = Array(s.unicodeScalars)
        guard sc.count >= 2, phonotacticsOK(sc) else { return false }
        guard thaiDictAvailable else { return true }   // without a dictionary, structure is all we can check
        if thaiWord(s) { return true }

        // Fast path: ICU word segmentation, every piece must be in the dictionary.
        let tok = NLTokenizerShim.thaiTokens(s)
        if tok.count > 1, tok.allSatisfy({ $0.unicodeScalars.count >= 2 && thaiWord($0) }) { return true }

        // Fallback: dictionary word-break over short strings.
        guard sc.count <= 40 else { return false }
        var ok = [Bool](repeating: false, count: sc.count + 1)
        ok[0] = true
        for i in 0..<sc.count where ok[i] {
            guard cls(sc[i]) == .c || cls(sc[i]) == .lead else { continue }
            var j = i + 2
            while j <= min(sc.count, i + 10) {
                if cls(sc[j - 1]) != .lead {
                    var v = String.UnicodeScalarView(); v.append(contentsOf: sc[i..<j])
                    if thaiWord(String(v)) { ok[j] = true }
                }
                j += 1
            }
        }
        return ok[sc.count]
    }

    // MARK: Decision

    func decide(_ typed: String, minLen: Int, ignored: Set<String>, midWord: Bool = false) -> Correction? {
        let sc = Array(typed.unicodeScalars)
        guard sc.count >= minLen, sc.count <= 60, !ignored.contains(typed.lowercased()) else { return nil }

        let thaiCount = sc.filter { LayoutMap.isThai($0) }.count

        // Typed Thai characters; maybe the user wanted English.
        if thaiCount == sc.count {
            if thaiValid(typed) { return nil }
            let en = LayoutMap.toEnglish(typed)
            let core = trimTrailingPunct(en)
            guard core.count >= minLen,
                  core.unicodeScalars.allSatisfy({ LayoutMap.isASCIILetter($0) || $0 == "'" }),
                  englishValid(core) else { return nil }
            return Correction(text: en, target: .en)
        }

        // Typed Latin characters; maybe the user wanted Thai.
        if thaiCount == 0, thaiDictAvailable {
            // Thai letters such as ค ต จ ข ช ภ ถ sit on the number row, so digits, - and = are allowed too.
            let extra = Set(";,./'[]`-=0123456789".unicodeScalars)
            guard sc.allSatisfy({ LayoutMap.isASCIILetter($0) || extra.contains($0) }),
                  sc.contains(where: { LayoutMap.isASCIILetter($0) }) else { return nil }
            // Many Thai letters (ษ ศ ซ ณ ธ ญ ฮ ...) are Shift+key, so a capital inside the word is normal.
            // Only skip things that look like acronyms.
            let upper = sc.filter { (0x41...0x5A).contains($0.value) }.count
            if upper >= 3 { return nil }
            if englishValid(typed) || englishValid(trimTrailingPunct(typed)) { return nil }
            // Paused mid-word: if it could still become an English word, leave it alone.
            if midWord, englishCouldContinue(typed) { return nil }
            let th = LayoutMap.toThai(typed)
            guard thaiValid(th) else { return nil }
            return Correction(text: th, target: .th)
        }
        return nil
    }

    func englishCouldContinue(_ prefix: String) -> Bool {
        let c = NSSpellChecker.shared.completions(forPartialWordRange: NSRange(location: 0, length: (prefix as NSString).length),
                                                  in: prefix, language: "en_US", inSpellDocumentWithTag: 0)
        return !(c ?? []).isEmpty
    }

    private func trimTrailingPunct(_ s: String) -> String {
        var u = Array(s.unicodeScalars)
        while let l = u.last, ",.;'?!".unicodeScalars.contains(l) { u.removeLast() }
        var v = String.UnicodeScalarView(); v.append(contentsOf: u)
        return String(v)
    }
}

import NaturalLanguage

enum NLTokenizerShim {
    static func thaiTokens(_ s: String) -> [String] {
        let t = NLTokenizer(unit: .word)
        t.setLanguage(.thai)
        t.string = s
        var out: [String] = []
        t.enumerateTokens(in: s.startIndex..<s.endIndex) { r, _ in out.append(String(s[r])); return true }
        return out
    }
}
