import Cocoa
import ServiceManagement
import Carbon.HIToolbox

// MARK: - Command-line helpers (no UI)

let args = CommandLine.arguments
if args.count >= 3, args[1] == "--convert" {
    print(LayoutMap.autoConvert(args[2]).text)
    exit(0)
}
if args.count >= 2, args[1] == "--selftest" {
    exit(SelfTest.run() ? 0 : 1)
}

// MARK: - CP AXTRA palette

enum Palette {
    static let blue   = NSColor(srgbRed: 48/255,  green: 111/255, blue: 199/255, alpha: 1)   // CP AXTRA
    static let yellow = NSColor(srgbRed: 246/255, green: 194/255, blue: 74/255,  alpha: 1)   // CP AXTRA
    static let green  = NSColor(srgbRed: 67/255,  green: 147/255, blue: 143/255, alpha: 1)   // Lotus
    static let red    = NSColor(srgbRed: 218/255, green: 56/255,  blue: 50/255,  alpha: 1)   // Makro
}

func makeIcon(background: NSColor, text: NSColor) -> NSImage {
    let img = NSImage(size: NSSize(width: 30, height: 18), flipped: false) { rect in
        background.setFill()
        NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 5, yRadius: 5).fill()
        let s = NSAttributedString(string: "ก/A", attributes: [.font: NSFont.systemFont(ofSize: 11, weight: .bold), .foregroundColor: text])
        let sz = s.size()
        s.draw(at: NSPoint(x: (rect.width - sz.width) / 2, y: (rect.height - sz.height) / 2))
        return true
    }
    img.isTemplate = false
    return img
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let defaults = UserDefaults.standard
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()
    private let keyTap = KeyTap()
    private var retryTimer: Timer?
    private var flashing = false
    private var ignoredWindow: IgnoredWordsController?

    private let defaultExcluded = ["com.apple.Terminal", "com.googlecode.iterm2", "com.apple.dt.Xcode", "com.microsoft.VSCode"]

    func applicationDidFinishLaunching(_ n: Notification) {
        defaults.register(defaults: ["autoCorrect": true, "minLength": 3, "idleCorrect": true,
                                     "excludedApps": defaultExcluded, "ignoredWords": [String]()])
        loadSettings()

        keyTap.onCorrection = { [weak self] in self?.flash() }
        keyTap.onIgnoredChanged = { [weak self] in
            guard let self else { return }
            self.saveSettings()
            self.ignoredWindow?.reload(self.keyTap.ignored)
        }
        keyTap.onConvertSelection = { [weak self] in self?.convertSelection() }

        menu.delegate = self
        item.menu = menu
        item.button?.toolTip = "Thai/English layout fixer"

        NSApp.servicesProvider = self
        NSUpdateDynamicServices()

        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            self?.keyTap.resetAll()
        }
        DistributedNotificationCenter.default().addObserver(forName: NSNotification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String), object: nil, queue: .main) { [weak self] _ in
            self?.keyTap.resetBuffer()
        }

        requestPermissions()
        tryStartTap()
        retryTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.tryStartTap() }
        refreshIcon()
    }

    // MARK: settings

    private func loadSettings() {
        keyTap.autoCorrect = defaults.bool(forKey: "autoCorrect")
        keyTap.minLength = defaults.integer(forKey: "minLength")
        keyTap.idleCorrect = defaults.bool(forKey: "idleCorrect")
        keyTap.excludedApps = Set(defaults.stringArray(forKey: "excludedApps") ?? [])
        keyTap.ignored = Set(defaults.stringArray(forKey: "ignoredWords") ?? [])
    }

    private func saveSettings() {
        defaults.set(keyTap.autoCorrect, forKey: "autoCorrect")
        defaults.set(keyTap.minLength, forKey: "minLength")
        defaults.set(keyTap.idleCorrect, forKey: "idleCorrect")
        defaults.set(Array(keyTap.excludedApps), forKey: "excludedApps")
        defaults.set(Array(keyTap.ignored), forKey: "ignoredWords")
    }

    // MARK: permissions and icon

    private func requestPermissions() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
        if !CGPreflightListenEventAccess() { _ = CGRequestListenEventAccess() }
    }

    private func tryStartTap() {
        // Only create the tap once macOS has really granted access; a tap made earlier can stay deaf.
        let trusted = AXIsProcessTrusted() && CGPreflightListenEventAccess()
        if trusted, !keyTap.isRunning { _ = keyTap.start() }
        if !trusted, keyTap.isRunning { keyTap.stop() }
        refreshIcon()
    }

    private func refreshIcon() {
        guard !flashing else { return }
        let img: NSImage
        if !keyTap.isRunning { img = makeIcon(background: Palette.red, text: .white) }
        else if !keyTap.autoCorrect { img = makeIcon(background: Palette.yellow, text: NSColor(white: 0.15, alpha: 1)) }
        else { img = makeIcon(background: Palette.blue, text: .white) }
        item.button?.image = img
    }

    private func flash() {
        flashing = true
        item.button?.image = makeIcon(background: Palette.green, text: .white)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.flashing = false
            self?.refreshIcon()
        }
    }

    // MARK: menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        refreshIcon()

        let status: String
        if !keyTap.isRunning { status = "⚠︎ Needs Accessibility + Input Monitoring permission" }
        else if keyTap.autoCorrect { status = "Auto-correct is on" }
        else { status = "Auto-correct is paused" }
        let head = NSMenuItem(title: status, action: nil, keyEquivalent: "")
        head.isEnabled = false
        menu.addItem(head)
        if !Detector.shared.thaiDictAvailable {
            let w = NSMenuItem(title: "⚠︎ Thai dictionary off: enable it in Dictionary.app → Settings", action: nil, keyEquivalent: "")
            w.isEnabled = false
            menu.addItem(w)
        }
        menu.addItem(.separator())

        let auto = NSMenuItem(title: "Auto-correct while typing", action: #selector(toggleAuto), keyEquivalent: "")
        auto.state = keyTap.autoCorrect ? .on : .off
        menu.addItem(auto)

        let idle = NSMenuItem(title: "Also correct when I pause typing (no space)", action: #selector(toggleIdle), keyEquivalent: "")
        idle.state = keyTap.idleCorrect ? .on : .off
        menu.addItem(idle)

        let lenItem = NSMenuItem(title: "Minimum word length", action: nil, keyEquivalent: "")
        let lenMenu = NSMenu()
        for n in 3...6 {
            let m = NSMenuItem(title: "\(n) characters", action: #selector(setMinLength(_:)), keyEquivalent: "")
            m.tag = n
            m.state = keyTap.minLength == n ? .on : .off
            lenMenu.addItem(m)
        }
        lenItem.submenu = lenMenu
        menu.addItem(lenItem)
        menu.addItem(.separator())

        let conv = NSMenuItem(title: "Convert selected text      ⌃⌥Space", action: #selector(convertSelectionMenu), keyEquivalent: "")
        menu.addItem(conv)
        let rev = NSMenuItem(title: "Revert last correction      ⌫ or ⌃⌥Z", action: #selector(revertMenu), keyEquivalent: "")
        rev.isEnabled = keyTap.last != nil
        menu.addItem(rev)
        menu.addItem(.separator())

        if let app = NSWorkspace.shared.frontmostApplication, let id = app.bundleIdentifier, app != NSRunningApplication.current {
            let ex = NSMenuItem(title: "Don't auto-correct in \(app.localizedName ?? id)", action: #selector(toggleExcluded(_:)), keyEquivalent: "")
            ex.representedObject = id
            ex.state = keyTap.excludedApps.contains(id) ? .on : .off
            menu.addItem(ex)
        }
        let manage = NSMenuItem(title: "Manage ignored words… (\(keyTap.ignored.count))", action: #selector(manageIgnored), keyEquivalent: "")
        menu.addItem(manage)
        menu.addItem(.separator())

        let login = NSMenuItem(title: "Launch at login", action: #selector(toggleLogin), keyEquivalent: "")
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)
        if !keyTap.isRunning {
            menu.addItem(NSMenuItem(title: "Open Privacy settings…", action: #selector(openPrivacy), keyEquivalent: ""))
        }
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        for m in menu.items where m.target == nil && m.action != #selector(NSApplication.terminate(_:)) { m.target = self }
        for m in lenMenu.items { m.target = self }
    }

    @objc private func toggleAuto() { keyTap.autoCorrect.toggle(); saveSettings(); refreshIcon() }
    @objc private func toggleIdle() { keyTap.idleCorrect.toggle(); saveSettings() }
    @objc private func setMinLength(_ s: NSMenuItem) { keyTap.minLength = s.tag; saveSettings() }
    @objc private func toggleExcluded(_ s: NSMenuItem) {
        guard let id = s.representedObject as? String else { return }
        if keyTap.excludedApps.contains(id) { keyTap.excludedApps.remove(id) } else { keyTap.excludedApps.insert(id) }
        saveSettings()
    }
    @objc private func manageIgnored() {
        if ignoredWindow == nil {
            ignoredWindow = IgnoredWordsController(words: keyTap.ignored) { [weak self] set in
                self?.keyTap.ignored = set
                self?.saveSettings()
            }
        } else {
            ignoredWindow?.reload(keyTap.ignored)
        }
        ignoredWindow?.show()
    }
    @objc private func revertMenu() { keyTap.revert() }
    @objc private func convertSelectionMenu() {
        // Let the menu close and focus return to the app first.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in self?.convertSelection() }
    }
    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch { NSSound.beep() }
    }
    @objc private func openPrivacy() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    // MARK: convert selection (hotkey / menu)

    func convertSelection() {
        let pb = NSPasteboard.general
        let saved: [[(NSPasteboard.PasteboardType, Data)]] = (pb.pasteboardItems ?? []).map { item in
            item.types.compactMap { t in item.data(forType: t).map { (t, $0) } }
        }
        let before = pb.changeCount
        Typist.key(CGKeyCode(kVK_ANSI_C), flags: .maskCommand)

        var waited = 0.0
        while pb.changeCount == before && waited < 0.4 {
            RunLoop.current.run(until: Date().addingTimeInterval(0.02)); waited += 0.02
        }
        func restore() {
            pb.clearContents()
            for entry in saved {
                let it = NSPasteboardItem()
                for (t, d) in entry { it.setData(d, forType: t) }
                pb.writeObjects([it])
            }
        }
        guard pb.changeCount != before, let text = pb.string(forType: .string), !text.isEmpty else { restore(); NSSound.beep(); return }

        let r = LayoutMap.autoConvert(text)
        pb.clearContents()
        pb.setString(r.text, forType: .string)
        Typist.key(CGKeyCode(kVK_ANSI_V), flags: .maskCommand)
        if let t = r.target { InputSource.select(t) }
        flash()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { restore() }
    }

    // MARK: Services (right-click → Services)

    @objc func fixLayout(_ pboard: NSPasteboard, userData: String, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        guard let s = pboard.string(forType: .string), !s.isEmpty else { error.pointee = "No text selected"; return }
        let r = LayoutMap.autoConvert(s)
        pboard.clearContents()
        pboard.setString(r.text, forType: .string)
        if let t = r.target { DispatchQueue.main.async { InputSource.select(t) } }
        DispatchQueue.main.async { [weak self] in self?.flash() }
    }

    @objc func revertLast(_ pboard: NSPasteboard, userData: String, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        // Wait for the context menu to close so the keystrokes go to the text field.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            if self?.keyTap.revert() == true { self?.flash() }
        }
    }

    @objc func copyFixedLayout(_ pboard: NSPasteboard, userData: String, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        guard let s = pboard.string(forType: .string), !s.isEmpty else { error.pointee = "No text selected"; return }
        let out = LayoutMap.autoConvert(s).text
        DispatchQueue.main.async { [weak self] in
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(out, forType: .string)
            self?.flash()
        }
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
