import AppKit
import SwiftUI
import Network
import UserNotifications

final class Delegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    private let model = Model()
    private let panel = NSPopover()
    private let monitor = NWPathMonitor()
    private let smoke = CommandLine.arguments.contains("--check")
    private var item: NSStatusItem!
    private var timer: Timer?
    private var pending: DispatchWorkItem?
    private var running = false
    private var again = false
    private var loss = LossMonitor()
    private let defaults = UserDefaults.standard

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.target = self
        item.button?.action = #selector(togglePanel)
        updateButton()
        panel.behavior = .transient
        panel.contentViewController = NSHostingController(rootView: Panel(model: model))
        if !smoke {
            model.refresh = { [weak self] in self?.check() }
            model.protect = { [weak self] in self?.check(protect: true) }
            model.consent = { [weak self] in self?.consent() }
            model.alerts = defaults.bool(forKey: "alerts")
            if model.alerts { UNUserNotificationCenter.current().delegate = self }
            monitor.pathUpdateHandler = { [weak self] _ in self?.schedule(after: 1.5) }
            monitor.start(queue: .main)
            timer = Timer.scheduledTimer(withTimeInterval: 45, repeats: true) { [weak self] _ in self?.check() }
            timer?.tolerance = 4
        }
        check()
    }

    private func updateButton() {
        let level = model.checks?.severity
        item.button?.image = NSImage(systemSymbolName: level?.symbol ?? "shield", accessibilityDescription: "Wi-Fi Guard")
        item.button?.title = " " + (level?.label ?? "…")
    }

    @objc private func togglePanel() {
        guard let button = item.button else { return }
        if panel.isShown { panel.performClose(nil); return }
        NSApp.activate(ignoringOtherApps: true)
        panel.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }

    private func schedule(after seconds: Double) {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.check() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    private func check(protect: Bool = false) {
        guard !running else { again = true; return }
        running = true
        model.busy = true
        DispatchQueue.global(qos: .utility).async {
            let action = protect ? Local.service.protect() : nil
            let result = Local.read()
            DispatchQueue.main.async {
                self.complete(result, action: action)
            }
        }
    }

    private func complete(_ result: Checks, action: Outcome?) {
        running = false
        model.busy = false
        model.checks = result
        updateButton()
        if smoke {
            item.button?.performClick(nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                let shown = self.panel.isShown && self.panel.contentSize.height > 100
                print(result.summary, "popover=\(shown ? "shown" : "failed")")
                self.panel.close()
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
        timer?.invalidate()
        monitor.cancel()
    }
}

let app = NSApplication.shared
let delegate = Delegate()
app.delegate = delegate
app.run()
