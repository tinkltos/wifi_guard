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
    var close = {}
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

    static var panelHeight: CGFloat {
        min(400, max(240, (NSScreen.main?.visibleFrame.height ?? 600) - 48))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: state.severity.symbol)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(state.severity.color)
                Text("Wi-Fi Guard").font(.headline).lineLimit(1).layoutPriority(1)
                Spacer(minLength: 4)
                Text(model.checks == nil ? "Перевірка…" : state.severity.label)
                    .font(.caption.weight(.semibold)).foregroundStyle(state.severity.color)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(state.severity.color.opacity(0.12), in: Capsule())
                Button(action: model.close) { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                    .buttonStyle(.plain).help("Закрити панель").accessibilityLabel("Закрити панель")
            }.padding(12)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 9) {
                    row("Wi-Fi", wifi, state.wifi == .encrypted)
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
                    if state.wifi == .open || state.wifi == .weak {
                        Label("Відкритий або слабкий Wi-Fi. Оберіть захищену мережу, якщо можливо.", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(Color.orange).font(.caption)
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
