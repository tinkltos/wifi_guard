import SwiftUI

extension Severity {
    var label: String {
        switch self {
        case .passed: return "Перевірено"
        case .warning: return "Увага"
        case .risk: return "Ризик"
        }
    }
    var symbol: String {
        switch self {
        case .passed: return "checkmark.shield.fill"
        case .warning: return "exclamationmark.shield"
        case .risk: return "xmark.shield.fill"
        }
    }
    var color: Color {
        switch self {
        case .passed: return .green
        case .warning: return .orange
        case .risk: return .red
        }
    }
}

final class Model: ObservableObject {
    @Published var checks: Checks?
    @Published var busy = true
    @Published var notice = ""
    @Published var alerts = false
    @Published var permission = ""
    var protect = {}
    var refresh = {}
    var consent = {}
}

struct Panel: View {
    @ObservedObject var model: Model
    private var state: Checks { model.checks ?? Checks() }
    private let unknown = "Невідомо"
    private var wifi: String {
        switch state.wifi {
        case .open: return "Відкрита мережа"
        case .encrypted: return "Є шифрування"
        case .weak: return "Слабке шифрування"
        case .unknown: return unknown
        }
    }
    private var tunnel: String {
        switch state.tunnel {
        case .healthy: return "Підключено"
        case .connecting: return "Підключення…"
        case .disconnected: return "Вимкнено"
        case .unhealthy: return "Збій мережі"
        case .missing: return "Потрібно встановити"
        case .unknown: return unknown
        }
    }
    private var mode: String {
        switch state.mode {
        case .full: return "Трафік і DNS"
        case .dnsOnly: return "Лише DNS"
        case .proxy: return "Лише проксі"
        case .tunnelOnly: return "Без DNS"
        case .unknown: return unknown
        }
    }
    private func toggle(_ value: Toggle) -> String {
        value == .on ? "Увімкнено" : value == .off ? "Вимкнено" : unknown
    }
    private func row(_ label: String, _ value: String, _ ok: Bool) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(value).fontWeight(.medium)
            Image(systemName: ok ? "checkmark.circle" : "exclamationmark.triangle")
                .foregroundStyle(ok ? Color.secondary : Color.orange)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Wi-Fi Guard", systemImage: state.severity.symbol).font(.headline)
                Spacer()
                Text(model.checks == nil ? "Перевірка…" : state.severity.label)
                    .bold().foregroundStyle(state.severity.color)
            }
            Divider()
            row("Wi-Fi", wifi, state.wifi == .encrypted)
            row("WARP", tunnel, state.tunnel == .healthy)
            row("Режим", mode, state.mode == .full)
            row("Брандмауер", toggle(state.firewall), state.firewall == .on)
            row("Режим невидимості", toggle(state.stealth), state.stealth == .on)
            Divider()
            if state.tunnel == .missing {
                Text("Встановіть Cloudflare WARP для macOS, відкрийте його та завершіть налаштування.")
                Link("Інструкції Cloudflare ↗", destination: URL(string: "https://developers.cloudflare.com/warp-client/get-started/macos/")!)
            } else {
                Text("Кнопка вмикає WARP і спрямовує трафік та DNS через Cloudflare. Якщо тунель обірветься, інтернет може працювати без нього.")
                Button(action: model.protect) {
                    Text(model.busy ? "Перевірка…" : "Захистити з’єднання").frame(maxWidth: .infinity)
                }.controlSize(.large).buttonStyle(.borderedProminent).disabled(model.busy || state.full)
                if state.full { Text("WARP уже активний.").bold() }
                if !model.notice.isEmpty && !state.full { Text(model.notice).bold() }
                if state.tunnel == .unknown || state.mode == .unknown {
                    Text("Відкрийте WARP і перевірте налаштування або політику організації.")
                }
            }
            if state.wifi == .open || state.wifi == .weak {
                Text("Wi-Fi залишається вразливим. За можливості оберіть захищену мережу.").bold()
            }
            if state.firewall != .on || state.stealth != .on {
                Divider()
                Text("Налаштуйте один раз у macOS").font(.headline)
                Text("Системні параметри → Мережа → Брандмауер. Увімкніть його. У «Параметрах» увімкніть режим невидимості. Підтвердьте зміни в macOS, якщо буде запит.")
            }
            Divider()
            Button(model.alerts ? "Вимкнути сповіщення" : "Сповіщати про втрату захисту", action: model.consent)
            if !model.permission.isEmpty { Text(model.permission) }
            Text("Перевірки не гарантують безпеки чи анонімності. Після виходу моніторинг припиняється.")
                .foregroundStyle(.secondary)
            HStack {
                Button("Перевірити зараз", action: model.refresh).disabled(model.busy)
                Spacer()
                Button("Вийти") { NSApp.terminate(nil) }
            }
        }
        .font(.callout).fixedSize(horizontal: false, vertical: true)
        .padding(16).frame(width: 364)
    }
}
