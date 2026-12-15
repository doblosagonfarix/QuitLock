import Cocoa
import ServiceManagement

// Global state, because the event tap callback is a C function
var blockingEnabled = UserDefaults.standard.object(forKey: "blockingEnabled") as? Bool ?? true
var gameModeAuto = UserDefaults.standard.object(forKey: "gameModeAuto") as? Bool ?? false
var inGameMode = false
var globalTap: CFMachPort?

// Game mode heuristic, like macOS: the frontmost app is a game and is fullscreen
func detectGameMode() -> Bool {
    guard let app = NSWorkspace.shared.frontmostApplication else { return false }
    var isGame = false
    if let url = app.bundleURL, let b = Bundle(url: url),
       let cat = b.object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String,
       cat.lowercased().contains("games") { isGame = true }
    let name = ((app.localizedName ?? "") + " " + (app.executableURL?.lastPathComponent ?? "")).lowercased()
    if name.contains("java") || name.contains("minecraft") { isGame = true } // Minecraft Java runs as a java process
    guard isGame else { return false }

    let pid = app.processIdentifier
    guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return false }
    let screens = NSScreen.screens.map { $0.frame.size }
    for w in windows {
        guard (w[kCGWindowOwnerPID as String] as? Int32) == pid,
              (w[kCGWindowLayer as String] as? Int) == 0,
              let bd = w[kCGWindowBounds as String] as? [String: CGFloat],
              let gw = bd["Width"], let gh = bd["Height"] else { continue }
        if screens.contains(where: { abs($0.width - gw) < 2 && abs($0.height - gh) < 2 }) { return true }
    }
    return false
}

func tapCallback(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, refcon: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        if let t = globalTap { CGEvent.tapEnable(tap: t, enable: true) }
        return Unmanaged.passUnretained(event)
    }
    guard blockingEnabled || (gameModeAuto && inGameMode), type == .keyDown else { return Unmanaged.passUnretained(event) }

    let flags = event.flags
    let onlyCmd = flags.contains(.maskCommand)
        && !flags.contains(.maskControl)
        && !flags.contains(.maskAlternate)
    guard onlyCmd else { return Unmanaged.passUnretained(event) }

    let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
    let char = NSEvent(cgEvent: event)?.charactersIgnoringModifiers?.lowercased()
    if keyCode == 12 || char == "q" {
        return nil // swallow Cmd+Q
    }
    return Unmanaged.passUnretained(event)
}

class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem!
    let blockItem = NSMenuItem(title: "Disable Cmd+Q", action: #selector(toggleBlock), keyEquivalent: "")
    let permissionItem = NSMenuItem(title: "Grant Accessibility Permission…", action: #selector(requestPermission), keyEquivalent: "")
    let loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLogin), keyEquivalent: "")
    let gameItem = NSMenuItem(title: "Auto-disable in Game Mode", action: #selector(toggleGameMode), keyEquivalent: "")
    var permissionTimer: Timer?
    var gameTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        let menu = NSMenu()
        blockItem.target = self
        permissionItem.target = self
        loginItem.target = self
        gameItem.target = self
        menu.addItem(blockItem)
        menu.addItem(gameItem)
        menu.addItem(.separator())
        menu.addItem(permissionItem)
        menu.addItem(loginItem)
        menu.addItem(.separator())
        let quitItem = NSMenuItem(title: "Quit QuitLock", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        menu.addItem(quitItem)
        statusItem.menu = menu

        checkPermission(prompt: true)
        refresh()

        // Poll until Accessibility permission is granted
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] t in
            if globalTap == nil { self?.installTap() }
            if globalTap != nil { t.invalidate() }
            self?.refresh()
        }

        gameTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in self?.checkGame() }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self?.checkGame() }
        }
    }

    func checkGame() {
        let now = gameModeAuto && detectGameMode()
        if now != inGameMode { inGameMode = now; refresh() }
    }

    @objc func toggleGameMode() {
        gameModeAuto.toggle()
        UserDefaults.standard.set(gameModeAuto, forKey: "gameModeAuto")
        checkGame()
        refresh()
    }

    func checkPermission(prompt: Bool) {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: prompt] as CFDictionary
        if AXIsProcessTrustedWithOptions(opts) { installTap() }
    }

    func installTap() {
        guard globalTap == nil else { return }
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap,
                                          place: .headInsertEventTap,
                                          options: .defaultTap,
                                          eventsOfInterest: mask,
                                          callback: tapCallback,
                                          userInfo: nil) else { return }
        globalTap = tap
        let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), src, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    func refresh() {
        let running = globalTap != nil
        blockItem.state = blockingEnabled ? .on : .off
        blockItem.isEnabled = running
        gameItem.state = gameModeAuto ? .on : .off
        gameItem.isEnabled = running
        permissionItem.isHidden = running
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off

        let symbol: String
        if !running { symbol = "exclamationmark.triangle" }
        else if blockingEnabled { symbol = "lock.fill" }
        else if gameModeAuto && inGameMode { symbol = "gamecontroller.fill" }
        else { symbol = "command" }
        let img = NSImage(systemSymbolName: symbol, accessibilityDescription: "QuitLock")
        img?.isTemplate = true
        statusItem.button?.image = img
        statusItem.button?.toolTip = (blockingEnabled || (gameModeAuto && inGameMode)) ? "Cmd+Q disabled" : "Cmd+Q enabled"
    }

    @objc func toggleBlock() {
        blockingEnabled.toggle()
        UserDefaults.standard.set(blockingEnabled, forKey: "blockingEnabled")
        refresh()
    }

    @objc func requestPermission() {
        checkPermission(prompt: true)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch { NSSound.beep() }
        refresh()
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory) // no Dock icon
app.run()
