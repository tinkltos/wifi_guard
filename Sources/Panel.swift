import SwiftUI

extension Severity {
    var label: String {
        switch self {
        case .low: return "Низький"
        case .caution: return "Помірний"
        case .high: return "Високий"
        case .unknown: return "Невідомий"
        case .offline: return "Без Wi-Fi"
        }
    }
    var symbol: String {
        switch self {
        case .low: return "checkmark.shield.fill"
        case .high: return "xmark.shield.fill"
        case .offline: return "wifi.slash"
        default: return "exclamationmark.shield"
        }
    }
    var tint: NSColor {
        switch self {
        case .low: return .systemGreen
        case .high: return .systemRed
        case .offline: return .secondaryLabelColor
        default: return .systemOrange
        }
    }
    var color: Color { Color(nsColor: tint) }
}

extension Protection {
    var label: String {
        switch self {
        case .active: return "Активний"
        case .partial: return "Частковий"
        case .inactive: return "Вимкнено"
        case .connecting: return "Підключення…"
        case .unconfirmed: return "Не підтверджено"
        }
    }
    var color: Color {
        switch self {
        case .active: return .green
        case .inactive: return .red
        default: return .orange
        }
    }
}

extension WiFi {
    var protocolName: String {
        switch self {
        case .offline: return "—"
        case .unknown: return "Невідомо"
        case .open: return "Відкрита (без шифрування)"
        case .wep: return "WEP"
        case .dynamicWEP: return "Dynamic WEP"
        case .wpa: return "WPA Personal"
        case .wpaEnterprise: return "WPA Enterprise"
        case .mixed: return "WPA/WPA2 Personal"
        case .mixedEnterprise: return "WPA/WPA2 Enterprise"
        case .wpa2: return "WPA2"
        case .wpa2Personal: return "WPA2 Personal (PSK)"
        case .wpa2Enterprise: return "WPA2 Enterprise"
        case .wpa3: return "WPA3"
        case .wpa3Personal: return "WPA3 Personal (SAE)"
        case .wpa3Enterprise: return "WPA3 Enterprise"
        case .transition: return "WPA2/WPA3 (перехідний)"
        case .owe: return "OWE"
        case .oweTransition: return "OWE (перехідний)"
        }
    }
    var explanation: String {
        switch self {
        case .transition: return "Перехідний режим допускає підключення через WPA2."
        case .owe: return "OWE шифрує трафік, але не підтверджує справжність точки доступу."
        case .oweTransition: return "OWE не підтверджує точку доступу. Можливе відкрите підключення."
        case .offline: return "Немає підключення до Wi-Fi."
        case .unknown: return "Не вдалося визначити тип захисту Wi-Fi."
        default: return risk == .low ? "Оцінка лише за шифруванням. Довіру до мережі не перевірено." :
            "Відкрита мережа або застаріле шифрування. За можливості змініть мережу."
        }
    }
}

final class Model: ObservableObject {
    @Published var networkName: String?
    var location = {}
    @Published var checks: Checks?
    @Published var busy = true
    @Published var notice = ""
    @Published var alerts = false
    @Published var permission = ""
    var close = {}
    var protect = {}
    var refresh = {}
    var consent = {}
}

struct Panel: View {
    @ObservedObject var model: Model
    private var state: Checks { model.checks ?? Checks() }
    private let unknown = "Невідомо"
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

    static var panelHeight: CGFloat {
        min(540, max(240, (NSScreen.main?.visibleFrame.height ?? 600) - 48))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: state.severity.symbol)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(state.severity.color)
                Text("Wi-Fi Guard").font(.headline).lineLimit(1).layoutPriority(1)
                Spacer(minLength: 4)
                Text(model.checks == nil ? "Перевірка…" : "Wi-Fi · " + state.severity.label)
                    .font(.caption.weight(.semibold)).foregroundStyle(state.severity.color)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(state.severity.color.opacity(0.12), in: Capsule())
                Button(action: model.close) { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                    .buttonStyle(.plain).help("Закрити панель").accessibilityLabel("Закрити панель")
            }.padding(12)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 9) {
                    Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 7) {
                        GridRow {
                            Text("Мережа")
                            Text(verbatim: state.wifi == .offline ? "Немає підключення" : model.networkName ?? "Назва недоступна")
                                .fontWeight(.medium).lineLimit(2).privacySensitive()
                        }
                        GridRow {
                            Text("Шифрування")
                            Text(state.wifi.protocolName).fontWeight(.medium)
                        }
                        GridRow {
                            Text("Ризик мережі")
                            Text(state.severity.label).bold().foregroundStyle(state.severity.color)
                        }
                        GridRow {
                            Text("Захист з’єднання")
                            Text(model.checks == nil ? "Перевірка…" : state.protection.label)
                                .bold().foregroundStyle(state.protection.color)
                        }
                    }
                    Text(state.wifi.explanation).font(.caption).foregroundStyle(.secondary)
                    if model.networkName == nil && state.wifi != .offline {
                        DisclosureGroup("Чому не видно назви?") {
                            Text("macOS може приховувати назву без дозволу на геолокацію. Guard не запитує координат. Дозвіл необов’язковий.")
                            Button("Дозвіл на геолокацію…", action: model.location)
                            Text("Системні параметри → Приватність і безпека → Служби локації.")
                        }.font(.caption)
                    }
                    Divider()
                    Text("Деталі захисту").font(.headline)
                    row("WARP", tunnel, state.tunnel == .healthy)
                    row("Режим", mode, state.mode == .full)
                    row("Брандмауер", toggle(state.firewall), state.firewall == .on)
                    row("Режим невидимості", toggle(state.stealth), state.stealth == .on)
                    Divider()
                    if state.tunnel == .missing {
                        Text("Встановіть офіційний WARP і завершіть його налаштування.")
                        Link("Інструкції Cloudflare ↗", destination: URL(string: "https://developers.cloudflare.com/warp-client/get-started/macos/")!)
                    } else if state.full {
                        Label("WARP активний", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(Color.green).fontWeight(.semibold)
                    } else {
                        Text("WARP спрямовує трафік і DNS через Cloudflare.").foregroundStyle(.secondary)
                        Button(action: model.protect) {
                            Text(model.busy ? "Перевірка…" : "Захистити з’єднання").frame(maxWidth: .infinity)
                        }.controlSize(.regular).buttonStyle(.borderedProminent).disabled(model.busy)
                        if !model.notice.isEmpty { Text(model.notice).bold() }
                        if state.tunnel == .unknown || state.mode == .unknown {
                            Text("Перевірте налаштування WARP.")
                        }
                    }
                    if state.firewall != .on || state.stealth != .on {
                        Divider()
                        Text("Налаштуйте один раз у macOS").font(.headline)
                        Text("Системні параметри → Мережа → Брандмауер → Параметри. Увімкніть брандмауер і режим невидимості.")
                        Button("Відкрити системні параметри") {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.Network-Settings.extension") { NSWorkspace.shared.open(url) }
                        }
                    }
                    Divider()
                    Button(model.alerts ? "Вимкнути сповіщення" : "Сповіщати про втрату захисту", action: model.consent)
                    if !model.permission.isEmpty { Text(model.permission).font(.caption) }
                    DisclosureGroup("Про захист") {
                        Text("Guard не гарантує безпеки чи анонімності. Якщо WARP обірветься, інтернет може працювати без тунелю. Після виходу перевірки припиняються.")
                            .font(.caption).foregroundStyle(.secondary).padding(.top, 4)
                    }.font(.caption)
                }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            HStack {
                Button("Перевірити зараз", action: model.refresh).disabled(model.busy)
                Spacer()
                Button("Вийти") { NSApp.terminate(nil) }
            }.padding(10)
        }.font(.callout).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
            .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}
