import Cocoa

enum SelfTest {
    static func run() -> Bool {
        var failures = 0
        func check(_ name: String, _ ok: Bool, _ detail: String = "") {
            print((ok ? "PASS " : "FAIL ") + name + (detail.isEmpty ? "" : "  → " + detail))
            if !ok { failures += 1 }
        }

        check("layout tables line up", LayoutMap.tablesAreConsistent)
        check("หียำพ → super", LayoutMap.autoConvert("หียำพ").text == "super", LayoutMap.autoConvert("หียำพ").text)
        check("l;ylfu → สวัสดี", LayoutMap.autoConvert("l;ylfu").text == "สวัสดี", LayoutMap.autoConvert("l;ylfu").text)
        check("round trip", LayoutMap.toEnglish(LayoutMap.toThai("Hello, world.")) == "Hello, world.")
        check("multi-word", LayoutMap.autoConvert("l;ylfu หียำพ").text == "สวัสดี super", LayoutMap.autoConvert("l;ylfu หียำพ").text)

        let d = Detector.shared
        check("Thai dictionary available", d.thaiDictAvailable)
        check("English spell check works", d.englishValid("super") && !d.englishValid("l;ylfu"))

        func decide(_ s: String) -> String { d.decide(s, minLen: 3, ignored: [])?.text ?? "nil" }
        // Should convert
        check("auto: หียำพ", decide("หียำพ") == "super", decide("หียำพ"))
        check("auto: l;ylfu", decide("l;ylfu") == "สวัสดี", decide("l;ylfu"))
        check("auto: l;ylfu,ru-  (สวัสดีครับ)", decide(LayoutMap.toEnglish("สวัสดีครับ")) == "สวัสดีครับ", decide(LayoutMap.toEnglish("สวัสดีครับ")))
        check("auto: Thai typed → hello", decide(LayoutMap.toThai("hello")) == "hello", decide(LayoutMap.toThai("hello")))
        check("auto: Thai typed → keyboard", decide(LayoutMap.toThai("keyboard")) == "keyboard", decide(LayoutMap.toThai("keyboard")))
        check("auto: EN-typed ภาษาไทย", decide(LayoutMap.toEnglish("ภาษาไทย")) == "ภาษาไทย", decide(LayoutMap.toEnglish("ภาษาไทย")))
        check("auto: EN-typed ขอบคุณมาก", decide(LayoutMap.toEnglish("ขอบคุณมาก")) == "ขอบคุณมาก", decide(LayoutMap.toEnglish("ขอบคุณมาก")))
        // Should leave alone
        for w in ["hello", "super", "สวัสดี", "ขอบคุณ", "kubectl", "ภาษาไทย", "API", "iPhone", "ok", "ผม", "github.com", "don't", "abc123", "v2.0", "2024", "e2e"] {
            check("leave alone: \(w)", decide(w) == "nil", decide(w))
        }
        check("paused mid English word is left alone", d.decide("supe", minLen: 3, ignored: [], midWord: true) == nil)
        let sentence = "ผมไปโรงเรียนวันนี้"
        let typedSentence = LayoutMap.toEnglish(sentence)
        check("no-space Thai sentence (idle)", d.decide(typedSentence, minLen: 3, ignored: [], midWord: true)?.text == sentence, d.decide(typedSentence, minLen: 3, ignored: [], midWord: true)?.text ?? "nil")
        check("ignored words are skipped", d.decide("l;ylfu", minLen: 3, ignored: ["l;ylfu"]) == nil)

        let t0 = Date()
        for w in ["l;ylfu", "kubectl", "xqzvw", "ภาษาไทยดีมาก", "ฟหกดเ้่า"] { _ = d.decide(w, minLen: 3, ignored: []) }
        let ms = Date().timeIntervalSince(t0) * 1000
        check("detection is fast (<250 ms for 5 words)", ms < 250, String(format: "%.0f ms", ms))

        print(failures == 0 ? "\nAll checks passed." : "\n\(failures) check(s) failed.")
        return failures == 0
    }
}
