import ApplicationServices
import Cocoa
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let tap = EventTap(config: Settings.clickConfig)
    private var statusItem: NSStatusItem!
    private var permissionTimer: Timer?
    private var pendingPermissionCheck: DispatchWorkItem?

    private let statusLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private lazy var enabledItem = item("Enabled", #selector(toggleEnabled))
    private lazy var loginItem = item("Launch at Login", #selector(toggleLaunchAtLogin))
    private lazy var permissionItem = item("Open Accessibility Settings…", #selector(openAccessibilitySettings))

    func applicationDidFinishLaunching(_ notification: Notification) {
        tap.enabled = Settings.enabled
        buildMenu()

        let prompt = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(prompt)

        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)

        // Posted whenever the Accessibility list changes; TCC updates just after it fires.
        // Any process can post it, so bursts are coalesced into a single check.
        DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("com.apple.accessibility.api"), object: nil, queue: .main
        ) { [weak self] _ in
            guard let self, self.pendingPermissionCheck == nil else { return }
            let work = DispatchWorkItem { [weak self] in
                self?.pendingPermissionCheck = nil
                self?.syncWithPermission()
            }
            self.pendingPermissionCheck = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
        }
        syncWithPermission()
    }

    func applicationWillTerminate(_ notification: Notification) {
        tap.stop()
    }

    // MARK: - Permission

    /// Starts or stops the tap to match the permission. While waiting for permission it
    /// also polls, as a fallback in case the change notification is missed; once running
    /// it relies on the notification alone, so an idle app does no periodic work.
    private func syncWithPermission() {
        let trusted = AXIsProcessTrusted()
        if trusted && !tap.isRunning {
            _ = tap.start()
        } else if !trusted && tap.isRunning {
            tap.stop()
        }
        if tap.isRunning {
            permissionTimer?.invalidate()
            permissionTimer = nil
        } else if permissionTimer == nil {
            permissionTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
                self?.syncWithPermission()
            }
            permissionTimer?.tolerance = 1
        }
        refresh()
    }

    @objc private func didWake() {
        tap.recover()
    }

    // MARK: - Menu

    private func buildMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "computermouse",
                                           accessibilityDescription: "Force Middle Click")

        let menu = NSMenu()
        menu.delegate = self
        statusLine.isEnabled = false
        menu.addItem(statusLine)
        menu.addItem(permissionItem)
        menu.addItem(.separator())
        menu.addItem(enabledItem)
        menu.addItem(loginItem)
        menu.addItem(.separator())
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        let about = NSMenuItem(title: "Force Middle Click \(version)", action: nil, keyEquivalent: "")
        about.isEnabled = false
        menu.addItem(about)
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
        refresh()
    }

    func menuWillOpen(_ menu: NSMenu) {
        syncWithPermission()
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    private func refresh() {
        let running = tap.isRunning
        statusLine.title = !running ? "Needs Accessibility permission"
            : tap.enabled ? "Force click → middle click" : "Paused"
        permissionItem.isHidden = running
        enabledItem.state = tap.enabled ? .on : .off
        statusItem.button?.appearsDisabled = !(running && tap.enabled)
    }

    private func item(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    @objc private func toggleEnabled() {
        tap.enabled.toggle()
        Settings.enabled = tap.enabled
        refresh()
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSAlert(error: error).runModal()
        }
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc private func openAccessibilitySettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        NSWorkspace.shared.open(url)
    }
}
