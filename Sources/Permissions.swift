import Cocoa

func accessibilityGranted() -> Bool { AXIsProcessTrusted() }
func inputMonitoringGranted() -> Bool { CGPreflightListenEventAccess() }
func permissionsGranted() -> Bool { accessibilityGranted() && inputMonitoringGranted() }

/// A friendly window that explains the two permissions PimPid needs and sends the user to each pane.
final class PermissionsController: NSObject, NSWindowDelegate {
    private let window: NSWindow
    private var timer: Timer?
    private var placed = false
    private let axStatus = NSTextField(labelWithString: "")
    private let imStatus = NSTextField(labelWithString: "")
    private let footer = NSTextField(wrappingLabelWithString: "")

    override init() {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 330),
                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
        super.init()
        window.title = "PimPid needs permission"
        window.isReleasedWhenClosed = false
        window.level = .floating
        window.delegate = self
        build()
    }

    private func build() {
        let v = window.contentView!

        let title = NSTextField(labelWithString: "Allow PimPid to see what you type")
        title.font = .systemFont(ofSize: 18, weight: .bold)
        title.frame = NSRect(x: 24, y: 285, width: 412, height: 26)
        v.addSubview(title)

        let intro = NSTextField(wrappingLabelWithString: "PimPid watches your typing to notice words typed in the wrong language (Thai/English). It never stores or sends anything. macOS needs you to switch on two permissions:")
        intro.font = .systemFont(ofSize: 13)
        intro.textColor = .secondaryLabelColor
        intro.frame = NSRect(x: 24, y: 225, width: 412, height: 54)
        v.addSubview(intro)

        row(in: v, y: 170, number: "1", name: "Accessibility", status: axStatus,
            button: "Open Accessibility Settings", action: #selector(openAccessibility))
        row(in: v, y: 105, number: "2", name: "Input Monitoring", status: imStatus,
            button: "Open Input Monitoring Settings", action: #selector(openInputMonitoring))

        footer.stringValue = "In each list, switch PimPid on. If it isn't listed, press + and choose PimPid from /Applications. This window closes by itself when both are on."
        footer.font = .systemFont(ofSize: 12)
        footer.textColor = .secondaryLabelColor
        footer.frame = NSRect(x: 24, y: 48, width: 412, height: 44)
        v.addSubview(footer)

        let reveal = NSButton(title: "Show PimPid in Finder", target: self, action: #selector(reveal))
        reveal.frame = NSRect(x: 20, y: 12, width: 170, height: 28)
        v.addSubview(reveal)
        let later = NSButton(title: "Later", target: self, action: #selector(close))
        later.frame = NSRect(x: 366, y: 12, width: 74, height: 28)
        v.addSubview(later)
    }

    private func row(in v: NSView, y: CGFloat, number: String, name: String, status: NSTextField, button: String, action: Selector) {
        let n = NSTextField(labelWithString: "\(number). \(name)")
        n.font = .systemFont(ofSize: 14, weight: .semibold)
        n.frame = NSRect(x: 24, y: y + 32, width: 250, height: 20)
        v.addSubview(n)
        status.font = .systemFont(ofSize: 13, weight: .semibold)
        status.alignment = .right
        status.frame = NSRect(x: 300, y: y + 32, width: 136, height: 20)
        v.addSubview(status)
        let b = NSButton(title: button, target: self, action: action)
        b.bezelStyle = .rounded
        b.bezelColor = Palette.blue        // CP AXTRA blue call-to-action
        b.frame = NSRect(x: 24, y: y, width: 412, height: 30)
        v.addSubview(b)
    }

    // MARK: show / refresh

    func show() {
        refresh()
        if !placed { window.center(); placed = true }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.refresh() }
    }

    private func refresh() {
        func set(_ f: NSTextField, _ ok: Bool) {
            f.stringValue = ok ? "✓ Allowed" : "✗ Not allowed yet"
            f.textColor = ok ? Palette.green : Palette.red
        }
        set(axStatus, accessibilityGranted())
        set(imStatus, inputMonitoringGranted())
        if permissionsGranted() {
            footer.stringValue = "All set. PimPid is now active."
            timer?.invalidate()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in self?.window.close() }
        }
    }

    func windowWillClose(_ notification: Notification) { timer?.invalidate(); timer = nil }

    // MARK: actions

    @objc private func close() { window.close() }

    @objc private func openAccessibility() {
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        open("Privacy_Accessibility")
    }

    @objc private func openInputMonitoring() {
        if !CGPreflightListenEventAccess() { _ = CGRequestListenEventAccess() }
        open("Privacy_ListenEvent")
    }

    @objc private func reveal() {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }

    private func open(_ pane: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
    }
}
