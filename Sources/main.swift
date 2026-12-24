import AppKit
import SwiftUI
import Network
import CoreLocation
import SystemConfiguration
import UserNotifications

final class GuardPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

// A native monochrome status item plus a small, independently colored dot.
final class StatusDot: NSView {
    var color: NSColor = .systemOrange { didSet { needsDisplay = true } }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.20).setFill()
        NSBezierPath(ovalIn: bounds).fill()
        color.setFill()
        NSBezierPath(ovalIn: bounds.insetBy(dx: 0.7, dy: 0.7)).fill()
    }
}

final class Delegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    private var locationManager: CLLocationManager?
    private let model = Model()
    private let panel = GuardPanel(contentRect: NSRect(x: 0, y: 0, width: 368, height: 400), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    private let monitor = NWPathMonitor()
    private let smoke = CommandLine.arguments.contains("--check")
    private var item: NSStatusItem!
    private let dot = StatusDot(frame: NSRect(x: 28, y: 0, width: 7, height: 7))
    private var networkStore: SCDynamicStore?
    private var networkPending = false
    private var connection: Connection?
    private var pending: DispatchWorkItem?
    private var running = false
    private var again = false
    private var loss = LossMonitor()
    private let defaults = UserDefaults.standard

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: 36)
        item.button?.target = self
        item.button?.action = #selector(togglePanel)
        if let button = item.button {
            dot.frame = NSRect(x: button.bounds.width - 8, y: (button.bounds.height - 7) / 2, width: 7, height: 7)
            dot.autoresizingMask = [.minXMargin, .minYMargin, .maxYMargin]
            dot.setAccessibilityElement(false)
            button.addSubview(dot)
        }
        updateButton()
        panel.isFloatingPanel = true
        panel.level = .popUpMenu
        panel.hasShadow = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.contentViewController = NSHostingController(rootView: Panel(model: model))
        model.close = { [weak self] in self?.panel.orderOut(nil) }
        if smoke { observeNetworkConfiguration() }
        if !smoke {
            model.location = { [weak self] in
                let manager = CLLocationManager()
                self?.locationManager = manager
                if manager.authorizationStatus == .notDetermined {
                    manager.requestWhenInUseAuthorization()
                } else if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices") {
                    NSWorkspace.shared.open(url)
                }
            }
            model.refresh = { [weak self] in self?.check() }
            model.protect = { [weak self] in self?.check(protect: true) }
            model.consent = { [weak self] in self?.consent() }
            model.alerts = defaults.bool(forKey: "alerts")
            if model.alerts { UNUserNotificationCenter.current().delegate = self }
            observeNetworkConfiguration()
            NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(onWake), name: NSWorkspace.didWakeNotification, object: nil)
        }
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            let types = path.availableInterfaces.map(\.type).filter { path.usesInterfaceType($0) }
            let first = self.connection == nil
            self.connection = .resolve(connected: path.status == .satisfied, used: types)
            if first { self.check() }
            else if !self.smoke { self.networkChanged() }
        }
        monitor.start(queue: .main)
        // One launch fallback if the initial path is delayed.
        schedule(after: 2)
    }

    private func updateButton() {
        let level = networkPending ? nil : model.checks?.severity
        item.button?.image = NSImage(systemSymbolName: level?.symbol ?? "shield", accessibilityDescription: "Wi-Fi Guard")
        dot.color = level?.tint ?? .systemOrange
        item.button?.title = ""
        item.button?.imagePosition = .imageOnly
        item.button?.toolTip = networkPending ? "Перевірка…" : model.checks?.tooltip ?? "Перевірка…"
        item.button?.setAccessibilityLabel(item.button?.toolTip)
    }

    @objc private func togglePanel() {
        guard let button = item.button else { return }
        if panel.isVisible { panel.orderOut(nil); return }
        let anchor = button.window?.convertToScreen(button.convert(button.bounds, to: nil)) ?? .zero
        let screen = NSScreen.screens.first(where: { $0.frame.intersects(anchor) }) ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }
        let w: CGFloat = 368
        let h = min(Panel.panelHeight, max(180, visible.height - 16))
        let x = min(max(anchor.midX - w / 2, visible.minX + 8), visible.maxX - w - 8)
        let y = min(max(anchor.minY - h - 6, visible.minY + 8), visible.maxY - h - 8)
        panel.setFrame(NSRect(x: x, y: y, width: w, height: h), display: true)
        panel.orderFrontRegardless()
    }

    // These subscriptions observe change events only. No SSIDs, IPs or dynamic-store values are read.
    private func observeNetworkConfiguration() {
        var context = SCDynamicStoreContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil)
        guard let store = SCDynamicStoreCreate(nil, "Wi-Fi Guard" as CFString, { _, _, info in
            guard let info else { return }
            Unmanaged<Delegate>.fromOpaque(info).takeUnretainedValue().networkChanged()
        }, &context) else { if smoke { print("networkStore=create failed code=\(SCError())") }; return }
        let keys = ["State:/Network/Global/IPv4", "State:/Network/Global/IPv6"] as CFArray
        let patterns = ["State:/Network/Interface/[^/]+/Link", "State:/Network/Interface/[^/]+/AirPort", "State:/Network/Service/[^/]+/IPv4", "State:/Network/Service/[^/]+/IPv6"] as CFArray
        guard SCDynamicStoreSetNotificationKeys(store, keys, patterns) else { if smoke { print("networkStore=keys failed code=\(SCError())") }; return }
        guard SCDynamicStoreSetDispatchQueue(store, DispatchQueue.main) else { if smoke { print("networkStore=queue failed code=\(SCError())") }; return }
        networkStore = store
    }
    @objc private func onWake() { networkChanged() }

    private func networkChanged() {
        networkPending = true
        model.networkName = nil
        model.checks = nil
        model.busy = true
        updateButton()
        schedule(after: 0.75)
    }

    private func schedule(after seconds: Double) {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.check() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    private func check(protect: Bool = false) {
        guard !running else { again = true; return }
        pending?.cancel()
        running = true
        networkPending = false
        model.busy = true
        let path = connection ?? .other
        DispatchQueue.global(qos: .utility).async {
            let action = protect ? Local.service.protect() : nil
            let result = Local.read(path)
            DispatchQueue.main.async {
                if !self.networkPending { self.model.networkName = result.name }
                self.complete(result.checks, action: action)
            }
        }
    }

    private func complete(_ result: Checks, action: Outcome?) {
        running = false
        if networkPending && !smoke {
            again = false
            schedule(after: 0.75)
            return
        }
        model.busy = false
        model.checks = result
        updateButton()
        if smoke {
            togglePanel()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                let shown = self.panel.isVisible && self.panel.frame.height > 100
                let fits = NSScreen.screens.contains { $0.visibleFrame.insetBy(dx: -1, dy: -1).contains(self.panel.frame) }
                let iconOnly = self.item.button?.title.isEmpty == true
                let matches = self.dot.color == result.severity.tint && self.item.button?.toolTip == result.tooltip
                print(result.summary, "riskUI=\(matches)", "popover=\(shown ? "shown" : "failed")", "onScreen=\(fits)", "iconOnly=\(iconOnly)", "statusDot=\(self.dot.superview != nil && self.dot.frame.width == 7)", "networkEvents=\(self.networkStore != nil)", "buttonWindow=\(self.item.button?.window != nil)", "panelSize=\(Int(self.panel.frame.width))x\(Int(self.panel.frame.height))")
                self.panel.orderOut(nil)
                NSApp.terminate(nil)
            }
            return
        }
        if result.full { model.notice = "" }
        else if action == .waiting {
            model.notice = "Очікуємо на WARP…"
            schedule(after: 4)
        } else if action != nil || !model.notice.isEmpty {
            model.notice = "Захист не підтверджено. Перевірте WARP."
        }
        if loss.update(result, enabled: model.alerts) {
            let content = UNMutableNotificationContent()
            content.title = "Wi-Fi Guard • Увага"
            content.body = result.full ? "Змінився стан Wi-Fi або брандмауера. Перевірте щит у рядку меню." :
                "Не вдалося підтвердити WARP для трафіку й DNS. Призупиніть важливі дії та перевірте з’єднання."
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "loss", content: content, trigger: nil))
        }
        if again { again = false; schedule(after: 1.5) }
    }

    private func consent() {
        if model.alerts {
            model.alerts = false
            defaults.set(false, forKey: "alerts")
            return
        }
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert]) { allowed, _ in
            DispatchQueue.main.async {
                self.model.alerts = allowed
                self.defaults.set(allowed, forKey: "alerts")
                self.model.permission = allowed ? "" : "Перевірте дозвіл у Системних параметрах → Сповіщення."
            }
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner])
    }

    func applicationWillTerminate(_ notification: Notification) {
        pending?.cancel()
        monitor.cancel()
        if let networkStore { SCDynamicStoreSetDispatchQueue(networkStore, nil) }
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }
}

let app = NSApplication.shared
let delegate = Delegate()
app.delegate = delegate
app.run()
