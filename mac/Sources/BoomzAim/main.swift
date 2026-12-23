import AppKit
import SwiftUI
import Carbon.HIToolbox

// MARK: global hotkeys (Carbon: no Accessibility permission needed)
final class HotKeys {
    static var actions: [UInt32: () -> Void] = [:]
    private static var refs: [EventHotKeyRef?] = []
    private static var installed = false

    static func add(_ key: Int, mods: Int = optionKey, _ action: @escaping () -> Void) {
        if !installed {
            installed = true
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, ev, _ -> OSStatus in
                var hk = EventHotKeyID()
                GetEventParameter(ev, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                  nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
                if let a = HotKeys.actions[hk.id] { DispatchQueue.main.async { a() } }
                return noErr
            }, 1, &spec, nil, nil)
        }
        let id = UInt32(actions.count + 1)
        actions[id] = action
        var ref: EventHotKeyRef?
        RegisterEventHotKey(UInt32(key), UInt32(mods), EventHotKeyID(signature: OSType(0x424D5A41), id: id),
                            GetApplicationEventTarget(), 0, &ref)
        refs.append(ref)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = Model.shared
    let reader = ScreenReader()
    var overlay: OverlayWindow!
    var overlayView: OverlayView!
    var hud: HUDPanel!
    var mini: HUDPanel!
    var status: NSStatusItem!
    var timer: Timer?
    var busy = false
    var prevApp: NSRunningApplication?

    var screen: NSScreen { NSScreen.screens.first ?? NSScreen.main! }

    func applicationDidFinishLaunching(_ n: Notification) {
        NSApp.setActivationPolicy(.accessory)
        buildOverlay()
        buildHUD()
        buildStatusItem()

        HotKeys.add(kVK_ANSI_R) { [weak self] in self?.startMeasure() }
        HotKeys.add(kVK_ANSI_H) { [weak self] in self?.toggleHUD() }
        HotKeys.add(kVK_LeftArrow) { Model.shared.windLeft() }
        HotKeys.add(kVK_RightArrow) { Model.shared.windRight() }
        HotKeys.add(kVK_UpArrow) { Model.shared.windFine(0.1) }
        HotKeys.add(kVK_DownArrow) { Model.shared.windFine(-0.1) }
        HotKeys.add(kVK_ANSI_0) { Model.shared.windMag(0) }

        if !ScreenReader.hasPermission { ScreenReader.askPermission() }
        timer = Timer.scheduledTimer(withTimeInterval: 0.8, repeats: true) { [weak self] _ in self?.tick() }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.overlay.setFrame(self.screen.frame, display: true)
        }
    }

    func buildOverlay() {
        let f = screen.frame
        overlay = OverlayWindow(contentRect: f, styleMask: [.borderless], backing: .buffered, defer: false)
        overlay.level = .statusBar
        overlay.backgroundColor = .clear
        overlay.isOpaque = false
        overlay.hasShadow = false
        overlay.ignoresMouseEvents = true
        overlay.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        overlayView = OverlayView(frame: NSRect(origin: .zero, size: f.size))
        overlayView.onDone = { [weak self] in self?.endMeasure() }
        overlay.contentView = overlayView
        overlay.setFrame(f, display: true)
        overlay.orderFrontRegardless()
    }

    func buildHUD() {
        let v = NSHostingView(rootView: HUDView(measure: { [weak self] in self?.startMeasure() },
                                                hide: { [weak self] in self?.toggleHUD() }))
        v.frame.size = v.fittingSize
        hud = HUDPanel(content: v)
        hud.setContentSize(v.fittingSize)
        let vf = screen.visibleFrame
        hud.setFrameTopLeftPoint(NSPoint(x: vf.minX + 12, y: vf.maxY - 90))
        hud.orderFrontRegardless()
        // keep the panel sized to its content
        Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in
            guard let self, let cv = self.hud.contentView else { return }
            let s = cv.fittingSize
            if abs(s.height - self.hud.frame.height) > 1 {
                let top = self.hud.frame.maxY
                self.hud.setFrame(NSRect(x: self.hud.frame.minX, y: top - s.height, width: s.width, height: s.height), display: true)
            }
        }

        let mv = NSHostingView(rootView: MiniView(onTap: { [weak self] in self?.toggleHUD() }))
        mv.frame.size = NSSize(width: 200, height: 32)
        mini = HUDPanel(content: mv)
        mini.setContentSize(NSSize(width: 200, height: 32))
        mini.setFrameTopLeftPoint(NSPoint(x: vf.minX + 12, y: vf.maxY - 90))
    }

    func buildStatusItem() {
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status.button?.title = "◎"
        let menu = NSMenu()
        menu.addItem(withTitle: "วัดเป้า (⌥R)", action: #selector(startMeasureObjc), keyEquivalent: "")
        menu.addItem(withTitle: "ย่อ / ขยายแผง (⌥H)", action: #selector(toggleHUD), keyEquivalent: "")
        menu.addItem(withTitle: "ขอสิทธิ์บันทึกหน้าจอ…", action: #selector(askPerm), keyEquivalent: "")
        menu.addItem(.separator())
        let tk = NSMenuItem(title: "ขีดแรงบาง / หนา", action: #selector(cycleTick), keyEquivalent: "")
        menu.addItem(tk)
        menu.addItem(.separator())
        menu.addItem(withTitle: "ออกจากแอป", action: #selector(quit), keyEquivalent: "q")
        for i in menu.items { i.target = self }
        status.menu = menu
    }

    @objc func startMeasureObjc() { startMeasure() }
    @objc func askPerm() {
        ScreenReader.askPermission()
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
    }
    @objc func cycleTick() {
        let cur = UserDefaults.standard.object(forKey: "tickW") as? Double ?? 1.0
        let next = cur >= 3 ? 0.5 : (cur < 1 ? 1.0 : cur + 1)
        UserDefaults.standard.set(next, forKey: "tickW")
        overlayView.needsDisplay = true
    }
    @objc func quit() { NSApp.terminate(nil) }

    @objc func toggleHUD() {
        model.visible.toggle()
        if model.visible {
            mini.orderOut(nil)
            hud.setFrameTopLeftPoint(NSPoint(x: mini.frame.minX, y: mini.frame.maxY))
            hud.orderFrontRegardless()
        } else {
            mini.setFrameTopLeftPoint(NSPoint(x: hud.frame.minX, y: hud.frame.maxY))
            hud.orderOut(nil)
            mini.orderFrontRegardless()
        }
        overlayView.needsDisplay = true
    }

    func startMeasure() {
        prevApp = NSWorkspace.shared.frontmostApplication
        model.measuring = 1
        overlay.ignoresMouseEvents = false
        NSApp.activate(ignoringOtherApps: true)
        overlay.makeKeyAndOrderFront(nil)
        overlay.makeFirstResponder(overlayView)
        overlayView.needsDisplay = true
    }

    func endMeasure() {
        overlay.ignoresMouseEvents = true
        overlayView.needsDisplay = true
        if let p = prevApp, p.bundleIdentifier != Bundle.main.bundleIdentifier { p.activate(options: []) }
    }

    func tick() {
        model.permission = ScreenReader.hasPermission
        guard model.permission, !busy, model.measuring == 0 else { return }
        busy = true
        let scr = screen
        Task {
            let r = await reader.read(screen: scr)
            await MainActor.run {
                self.busy = false
                guard let r else { return }
                if let g = r.geo { self.model.geo = g }
                self.model.angleRead = r.angle
            }
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
