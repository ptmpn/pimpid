import Cocoa
import Carbon.HIToolbox

// MARK: - Input source switching

enum InputSource {
    /// Selects the first enabled keyboard layout whose primary language is `lang`.
    static func select(_ lang: Lang) {
        let code = (lang == .th) ? "th" : "en"
        let filter: [CFString: Any] = [kTISPropertyInputSourceType: kTISTypeKeyboardLayout as Any,
                                       kTISPropertyInputSourceIsSelectCapable: true]
        guard let list = TISCreateInputSourceList(filter as CFDictionary, false)?.takeRetainedValue() as? [TISInputSource] else { return }
        for src in list {
            guard let p = TISGetInputSourceProperty(src, kTISPropertyInputSourceLanguages) else { continue }
            let langs = Unmanaged<CFArray>.fromOpaque(p).takeUnretainedValue() as? [String] ?? []
            if langs.first == code { TISSelectInputSource(src); return }
        }
    }
}

// MARK: - Synthetic typing

enum Typist {
    static let marker: Int64 = 0x4C46_5849   // tags our own events so the tap ignores them
    private static let source = CGEventSource(stateID: .privateState)

    static func key(_ code: CGKeyCode, flags: CGEventFlags = []) {
        for down in [true, false] {
            guard let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else { continue }
            e.flags = flags
            e.setIntegerValueField(.eventSourceUserData, value: marker)
            e.post(tap: .cgSessionEventTap)
        }
        usleep(1500)
    }

    static func backspace(_ n: Int) { for _ in 0..<n { key(CGKeyCode(kVK_Delete)) } }

    static func type(_ text: String) {
        for u in text.unicodeScalars {
            if u == "\n" { key(CGKeyCode(kVK_Return)); continue }
            if u == "\t" { key(CGKeyCode(kVK_Tab)); continue }
            let units = Array(String(u).utf16)
            for down in [true, false] {
                guard let e = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: down) else { continue }
                e.flags = []
                e.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
                e.setIntegerValueField(.eventSourceUserData, value: marker)
                e.post(tap: .cgSessionEventTap)
            }
            usleep(1500)
        }
    }
}

// MARK: - Debug log (~/Library/Logs/PimPid.log, only when the file ~/.pimpid-debug exists)

func debugLog(_ msg: @autoclosure () -> String) {
    let flag = NSHomeDirectory() + "/.pimpid-debug"
    guard FileManager.default.fileExists(atPath: flag) else { return }
    let path = NSHomeDirectory() + "/Library/Logs/PimPid.log"
    let line = "\(Date()) \(msg())\n"
    if let h = FileHandle(forWritingAtPath: path) { h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close() }
    else { try? line.write(toFile: path, atomically: true, encoding: .utf8) }
}

// MARK: - Event tap

final class KeyTap {
    enum Boundary {
        case none, space, tab, newline
        var text: String { switch self { case .none: return ""; case .space: return " "; case .tab: return "\t"; case .newline: return "\n" } }
    }

    struct Applied {
        let original: String
        let converted: String
        let boundary: Boundary
        let from: Lang
        let to: Lang
        var tail: String = ""     // what the user typed after the correction
        let at = Date()           // when the correction was made
    }

    // Settings (owned by AppDelegate)
    var autoCorrect = true
    var minLength = 3
    var idleCorrect = true          // also correct when typing pauses (Thai has no spaces)
    let idleDelay: TimeInterval = 0.7
    private var idleItem: DispatchWorkItem?
    var excludedApps: Set<String> = []
    var ignored: Set<String> = []

    // Callbacks
    var onCorrection: (() -> Void)?
    var onIgnoredChanged: (() -> Void)?
    var onConvertSelection: (() -> Void)?

    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var buffer: [Unicode.Scalar] = []
    private(set) var last: Applied?

    var isRunning: Bool { tap != nil }

    // MARK: lifecycle

    func start() -> Bool {
        if tap != nil { return true }
        let mask: CGEventMask = [CGEventType.keyDown, .keyUp, .leftMouseDown, .rightMouseDown]
            .reduce(0) { $0 | (1 << $1.rawValue) }
        let cb: CGEventTapCallBack = { _, type, event, refcon in
            let me = Unmanaged<KeyTap>.fromOpaque(refcon!).takeUnretainedValue()
            return me.handle(type, event)
        }
        guard let t = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                        eventsOfInterest: mask, callback: cb,
                                        userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        tap = t
        let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, t, 0)
        runLoopSource = src
        CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
        CGEvent.tapEnable(tap: t, enable: true)
        return true
    }

    func stop() {
        guard let t = tap else { return }
        CGEvent.tapEnable(tap: t, enable: false)
        CFMachPortInvalidate(t)
        tap = nil
        runLoopSource = nil
    }

    func resetBuffer() { buffer.removeAll() }
    func resetAll() { buffer.removeAll(); last = nil }

    // MARK: handling

    private func pass(_ e: CGEvent) -> Unmanaged<CGEvent>? { Unmanaged.passUnretained(e) }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let t = tap { CGEvent.tapEnable(tap: t, enable: true) }
            return pass(event)
        }
        if event.getIntegerValueField(.eventSourceUserData) == Typist.marker { return pass(event) }

        if type == .keyDown || type == .leftMouseDown || type == .rightMouseDown { idleItem?.cancel(); idleItem = nil }
        if type == .leftMouseDown || type == .rightMouseDown { resetAll(); return pass(event) }

        let code = Int(event.getIntegerValueField(.keyboardEventKeycode))
        let flags = event.flags

        // Hotkeys: Control+Option+Space (convert selection), Control+Option+Z (revert)
        if flags.contains(.maskControl), flags.contains(.maskAlternate), !flags.contains(.maskCommand) {
            if code == kVK_Space || code == kVK_ANSI_Z {
                if type == .keyDown {
                    DispatchQueue.main.async { [weak self] in
                        if code == kVK_Space { self?.onConvertSelection?() } else { self?.revert() }
                    }
                }
                return nil
            }
        }
        guard type == .keyDown else { return pass(event) }

        if flags.contains(.maskCommand) || flags.contains(.maskControl) || flags.contains(.maskAlternate) {
            resetAll(); return pass(event)
        }

        switch code {
        case kVK_Delete:
            // Backspace right after an auto-correction undoes it.
            if let l = last, l.tail.isEmpty, buffer.isEmpty, Date().timeIntervalSince(l.at) < 5 {
                revert()
                return nil
            }
            if !buffer.isEmpty { buffer.removeLast() }
            else if var l = last, !l.tail.isEmpty { l.tail.removeLast(); last = l }
            else { last = nil }
            scheduleIdle()
            return pass(event)
        case kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow, kVK_Home, kVK_End, kVK_PageUp, kVK_PageDown,
             kVK_Escape, kVK_ForwardDelete:
            resetAll(); return pass(event)
        case kVK_Space, kVK_Tab, kVK_Return, kVK_ANSI_KeypadEnter:
            let b: Boundary = code == kVK_Space ? .space : (code == kVK_Tab ? .tab : .newline)
            return boundary(b, event)
        default:
            break
        }

        var len = 0
        var units = [UniChar](repeating: 0, count: 8)
        event.keyboardGetUnicodeString(maxStringLength: 8, actualStringLength: &len, unicodeString: &units)
        var s = String(utf16CodeUnits: units, count: len)
        if s.isEmpty, let ns = NSEvent(cgEvent: event) { s = ns.characters ?? "" }
        debugLog("key code=\(code) chars=\(s.debugDescription) app=\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "?")")
        let printable = s.unicodeScalars.filter { $0.value >= 0x20 && $0.value != 0x7F && !(0xF700...0xF8FF).contains($0.value) }
        if printable.isEmpty { resetAll(); return pass(event) }
        buffer.append(contentsOf: printable)
        if buffer.count > 64 { buffer.removeAll() }
        if var l = last {
            l.tail += String(String.UnicodeScalarView(printable))
            last = l.tail.count > 60 ? nil : l
        }
        scheduleIdle()
        return pass(event)
    }

    private func scheduleIdle() {
        guard autoCorrect, idleCorrect, !buffer.isEmpty else { return }
        let item = DispatchWorkItem { [weak self] in self?.idleCheck() }
        idleItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + idleDelay, execute: item)
    }

    private func idleCheck() {
        idleItem = nil
        guard autoCorrect, idleCorrect, !buffer.isEmpty, !isFrontmostExcluded() else { return }
        let typed = String(String.UnicodeScalarView(buffer))
        let verdict = Detector.shared.decide(typed, minLen: minLength, ignored: ignored, midWord: true)
        debugLog("idle typed=\(typed.debugDescription) → \(verdict?.text ?? "nil")")
        guard let c = verdict else { return }
        Typist.backspace(typed.unicodeScalars.count)
        Typist.type(c.text)
        InputSource.select(c.target)
        last = Applied(original: typed, converted: c.text, boundary: .none, from: c.target == .th ? .en : .th, to: c.target)
        buffer.removeAll()
        onCorrection?()
    }

    private func boundary(_ b: Boundary, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        let typed = String(String.UnicodeScalarView(buffer))
        buffer.removeAll()
        let verdict = Detector.shared.decide(typed, minLen: minLength, ignored: ignored, midWord: false)
        debugLog("boundary typed=\(typed.debugDescription) auto=\(autoCorrect) excluded=\(isFrontmostExcluded()) → \(verdict?.text ?? "nil")")

        if autoCorrect, !typed.isEmpty, !isFrontmostExcluded(),
           let c = verdict {
            let from: Lang = c.target == .th ? .en : .th
            Typist.backspace(typed.unicodeScalars.count)
            Typist.type(c.text)
            Typist.type(b.text)
            InputSource.select(c.target)
            last = Applied(original: typed, converted: c.text, boundary: b, from: from, to: c.target)
            DispatchQueue.main.async { [weak self] in self?.onCorrection?() }
            return nil   // we typed the boundary ourselves
        }

        if var l = last {
            l.tail += b.text
            last = l.tail.count > 60 ? nil : l
        }
        return pass(event)
    }

    private func isFrontmostExcluded() -> Bool {
        guard let id = NSWorkspace.shared.frontmostApplication?.bundleIdentifier else { return false }
        return excludedApps.contains(id) || id.hasPrefix("com.jetbrains.")
    }

    // MARK: revert

    @discardableResult
    func revert() -> Bool {
        guard let l = last else { NSSound.beep(); return false }
        Typist.backspace(l.converted.unicodeScalars.count + l.boundary.text.unicodeScalars.count + l.tail.unicodeScalars.count)
        Typist.type(l.original)
        Typist.type(l.boundary.text)
        Typist.type(l.tail)
        InputSource.select(l.from)
        ignored.insert(l.original.lowercased())
        last = nil
        buffer.removeAll()
        onIgnoredChanged?()
        return true
    }
}
