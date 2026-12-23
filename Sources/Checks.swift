import Foundation

enum WiFi: String { case open, weak, encrypted, unknown }
enum Toggle: String { case on, off, unknown }
enum Tunnel: String { case healthy, connecting, disconnected, unhealthy, missing, unknown }
enum Mode: String { case full, dnsOnly, proxy, tunnelOnly, unknown }
enum Severity: String { case passed, warning, risk }

struct Checks {
    var wifi: WiFi = .unknown
    var firewall: Toggle = .unknown
    var stealth: Toggle = .unknown
    var tunnel: Tunnel = .unknown
    var mode: Mode = .unknown
    var full: Bool { tunnel == .healthy && mode == .full }
    var severity: Severity {
        if full && wifi == .encrypted && firewall == .on && stealth == .on { return .passed }
        if !full && (wifi == .open || wifi == .weak) { return .risk }
        return .warning
    }
    var summary: String {
        "wifi=\(wifi.rawValue) firewall=\(firewall.rawValue) stealth=\(stealth.rawValue) warp=\(tunnel.rawValue) mode=\(mode.rawValue) result=\(severity.rawValue)"
    }
}

enum Parse {
    private static func field(_ key: String, _ output: String?, prefixed: Bool = false) -> String? {
        let values = output?.split(whereSeparator: \.isNewline).compactMap { line -> String? in
            let parts = line.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            guard parts.count == 2 else { return nil }
            var name = parts[0].trimmingCharacters(in: .whitespaces)
            if prefixed, name.first == "(", let end = name.firstIndex(of: ")") {
                name = name[name.index(after: end)...].trimmingCharacters(in: .whitespaces)
            }
            guard name == key else { return nil }
            return parts[1].trimmingCharacters(in: .whitespaces).lowercased()
        }
        return values?.count == 1 ? values?.first : nil
    }

    static func wifi(_ output: String?) -> WiFi {
        switch field("Security", output) {
        case "none", "open": return .open
        case "wep", "wpa", "wpa personal", "wpa enterprise", "wpa/wpa2", "wpa/wpa2 personal": return .weak
        case "wpa2", "wpa3", "wpa2 personal", "wpa3 personal", "wpa2 enterprise", "wpa3 enterprise",
             "wpa2/wpa3", "wpa2/wpa3 personal", "wpa3 transition", "owe": return .encrypted
        default: return .unknown
        }
    }

    static func firewall(_ output: String?) -> Toggle {
        switch output?.trimmingCharacters(in: .whitespacesAndNewlines) {
        case "Firewall is enabled. (State = 1)", "Firewall is enabled. (State = 2)",
             "Firewall is set to block all non-essential incoming connections. (State = 2)": return .on
        case "Firewall is disabled. (State = 0)": return .off
        default: return .unknown
        }
    }

    static func stealth(_ output: String?) -> Toggle {
        switch output?.trimmingCharacters(in: .whitespacesAndNewlines) {
        case "Firewall stealth mode is on": return .on
        case "Firewall stealth mode is off": return .off
        default: return .unknown
        }
    }

    static func tunnel(_ output: String?) -> Tunnel {
        switch field("Status update", output) {
        case "connected":
            switch field("Network", output) {
            case "healthy": return .healthy
            case "unhealthy": return .unhealthy
            default: return .unknown
            }
        case "connecting": return .connecting
        case "disconnected": return .disconnected
        default: return .unknown
        }
    }

    static func mode(_ output: String?) -> Mode {
        switch field("Mode", output, prefixed: true) {
        case "warp", "warp+doh", "warp+dot", "warpwithdnsoverhttps", "warpwithdnsovertls": return .full
        case "doh", "dot", "dnsoverhttps", "dnsovertls": return .dnsOnly
        case "proxy", "warpproxy": return .proxy
        case "tunnel_only", "tunnelonly": return .tunnelOnly
        default: return .unknown
        }
    }
}

enum Command: Equatable {
    case security(String), firewall, stealth, status, settings, setFull, connect
}
typealias Runner = (Command) -> String?

enum Outcome: String { case ready, waiting, setup, failed }

struct GuardService {
    let run: Runner
    let missing: () -> Bool

    func read(_ interface: String?) -> Checks {
        var result = Checks()
        if let interface { result.wifi = Parse.wifi(run(.security(interface))) }
        result.firewall = Parse.firewall(run(.firewall))
        result.stealth = Parse.stealth(run(.stealth))
        if missing() { result.tunnel = .missing }
        else {
            result.mode = Parse.mode(run(.settings))
            result.tunnel = Parse.tunnel(run(.status))
        }
        return result
    }

    // Only the explicit button calls this. Recheck before each possible write.
    func protect() -> Outcome {
        if missing() { return .setup }
        let mode = Parse.mode(run(.settings))
        let status = Parse.tunnel(run(.status))
        guard mode != .unknown, status == .healthy || status == .disconnected else {
            return status == .connecting ? .waiting : .failed
        }
        if mode != .full {
            guard run(.setFull) != nil, Parse.mode(run(.settings)) == .full else { return .failed }
            return finish(Parse.tunnel(run(.status)))
        }
        return finish(status)
    }

    private func finish(_ status: Tunnel) -> Outcome {
        switch status {
        case .healthy: return .ready
        case .connecting: return .waiting
        case .disconnected: return run(.connect) == nil ? .failed : .waiting
        default: return .failed
        }
    }
}

struct LossMonitor {
    private var last: Checks?
    private var sent: Date?
    mutating func update(_ now: Checks, enabled: Bool, at date: Date = Date()) -> Bool {
        defer { last = now }
        guard enabled, let old = last,
              (old.full && !now.full) || (old.firewall == .on && now.firewall != .on)
              || (old.stealth == .on && now.stealth != .on)
              || (old.severity != .risk && now.severity == .risk)
              || (old.severity == .passed && now.severity != .passed),
              date.timeIntervalSince(sent ?? .distantPast) >= 300 else { return false }
        sent = date
        return true
    }
}
