import SwiftUI

extension Severity {
    var label: String {
        switch self {
        case .low: return "Низький ризик"
        case .caution: return "Помірний ризик"
        case .high: return "Високий ризик"
        case .unknown: return "Ризик невідомий"
        case .offline: return "Без підключення"
        case .unrated: return "Не оцінено"
        }
    }
    var symbol: String {
        switch self {
        case .low: return "checkmark.shield.fill"
        case .high: return "xmark.shield.fill"
        case .offline, .unrated: return "shield"
        default: return "exclamationmark.shield"
        }
    }
    var tint: NSColor {
        switch self {
        case .low: return .systemGreen
        case .high: return .systemRed
        case .offline, .unrated: return .secondaryLabelColor
        default: return .systemOrange
        }
    }
    var color: Color { Color(nsColor: tint) }
}

extension Connection {
    var title: String {
        switch self {
        case .wifi: return "Wi-Fi"
        case .ethernet: return "Ethernet (кабель)"
        case .cellular: return "Мобільна мережа"
        case .other: return "Інше підключення"
        case .offline: return "Немає підключення"
        }
    }
}

extension Checks {
    var tooltip: String { connection == .offline ? connection.title : connection.title + " · " + severity.label }
}

extension Protection {
    var label: String {
        switch self {
        case .active: return "WARP увімкнено"
        case .partial: return "Частковий захист"
        case .inactive: return "WARP вимкнено"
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
        case .transition: return "Мережа підтримує WPA3, але дозволяє й старіший WPA2. Підключайтеся лише до знайомої мережі."
        case .owe: return "Дані зашифровано, але невідомо, хто надає Wi-Fi. Уточніть назву мережі у власника."
        case .oweTransition: return "Можливе підключення без шифрування. За можливості оберіть іншу мережу."
        case .offline: return "Підключіться до Wi-Fi, щоб перевірити мережу."
        case .unknown: return "Не вдалося перевірити шифрування. Спробуйте «Перевірити зараз»."
        case .open: return "Wi-Fi не шифрує дані між Mac і роутером. За можливості перейдіть на іншу мережу."
        case .wep, .dynamicWEP, .wpa, .wpaEnterprise, .mixed, .mixedEnterprise:
            return "Ця мережа використовує застарілий захист. Оберіть Wi-Fi з WPA2 або WPA3."
        default: return "Дані між Mac і роутером зашифровані, тому їх складніше перехопити. Це не гарантує, що власнику мережі можна довіряти."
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
        min(480, max(240, (NSScreen.main?.visibleFrame.height ?? 600) - 48))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: state.severity.symbol)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(state.severity.color)
                Text("Wi-Fi Guard").font(.headline).lineLimit(1).layoutPriority(1)
                Spacer(minLength: 4)
                Label(model.checks == nil ? "Перевірка…" : state.severity.label,
                      systemImage: state.connection.icon)
                    .help(state.tooltip).accessibilityLabel(state.tooltip)
                    .lineLimit(1).minimumScaleFactor(0.85)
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
                            Label("Мережа", systemImage: state.connection.icon)
                            Text(verbatim: state.connection == .wifi ? (model.networkName ?? "Назва недоступна") : state.connection.title)
                                .fontWeight(.medium).lineLimit(2).privacySensitive()
                        }
                        if state.connection == .wifi {
                            GridRow {
                                Label("Шифрування", systemImage: state.wifi == .open ? "lock.open" : "key")
                                Text(state.wifi.protocolName).fontWeight(.medium)
                            }
                        }
                        GridRow {
                            Label("Ризик мережі", systemImage: "antenna.radiowaves.left.and.right")
                            Text(model.checks == nil ? "Перевірка…" : state.severity.label).bold().foregroundStyle(state.severity.color)
                        }
                        GridRow {
                            Label("Захист з’єднання", systemImage: "shield")
                            Text(model.checks == nil ? "Перевірка…" : state.tunnel == .missing ? "Немає WARP" : state.protection.label)
                                .bold().foregroundStyle(state.protection.color)
                        }
                    }
                    .labelStyle(.titleAndIcon)
                    if model.checks != nil {
                        Text(state.connection == .wifi ? state.wifi.explanation :
                             state.connection == .offline ? "Перевірте підключення до мережі." :
                             "Guard оцінює ризик лише для Wi-Fi. Захист WARP перевіряється окремо.").fixedSize(horizontal: false, vertical: true)
                    }
                    if state.connection == .wifi && model.networkName == nil && state.wifi != .offline {
                        DisclosureGroup("Чому не видно назву мережі Wi-Fi?") {
                            Text("macOS може приховувати назву без дозволу на геолокацію. Guard не запитує координат. Дозвіл необов’язковий.")
                            Button("Дозвіл на геолокацію…", action: model.location)
                            Text("Системні параметри → Приватність і безпека → Служби локації.")
                        }.font(.caption)
                    }
                    Divider()
                    if model.checks == nil {
                        ProgressView().controlSize(.small)
                    } else if state.tunnel == .missing {
                        Text("Встановіть офіційний WARP і завершіть його налаштування.")
                        Link("Інструкції Cloudflare ↗", destination: URL(string: "https://developers.cloudflare.com/warp-client/get-started/macos/")!)
                    } else if state.full {
                        Label("WARP шифрує з’єднання від Mac до Cloudflare.", systemImage: "checkmark.shield")
                            .foregroundStyle(.secondary)
                    } else {
                        if state.protection == .partial {
                            Text("Поточний режим WARP охоплює лише частину з’єднання.")
                        }
                        if state.protection == .connecting {
                            Text("Зачекайте, поки WARP підключиться.")
                        } else {
                            Text("У кафе чи готелі увімкніть WARP. Він шифрує з’єднання від Mac до Cloudflare.")
                        }
                        Button(action: model.protect) {
                            Text(model.busy ? "Перевірка…" : "Захистити з’єднання").frame(maxWidth: .infinity)
                        }.controlSize(.regular).buttonStyle(.borderedProminent).tint(.blue).disabled(model.busy || state.protection == .connecting)
                        if !model.notice.isEmpty { Text(model.notice).bold() }
                        if state.tunnel == .unknown || state.mode == .unknown {
                            Text("Перевірте налаштування WARP.")
                        }
                    }
                    Divider()
                    DisclosureGroup("Деталі захисту") {
                        VStack(alignment: .leading, spacing: 7) {
                            row("WARP", tunnel, state.tunnel == .healthy)
                            row("Режим WARP", mode, state.mode == .full)
                            Text("Режим визначає, чи охоплює WARP інтернет-трафік і запити адрес сайтів (DNS).").font(.caption)
                            row("Брандмауер", toggle(state.firewall), state.firewall == .on)
                            Text("Обмежує вхідні підключення до Mac.").font(.caption)
                            row("Режим невидимості", toggle(state.stealth), state.stealth == .on)
                            Text("Допомагає зробити Mac менш помітним у мережі.").font(.caption)
                        }.padding(.top, 6)
                    }
                    if model.checks != nil && (state.firewall != .on || state.stealth != .on) {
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
