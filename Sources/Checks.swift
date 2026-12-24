import Foundation
import CoreWLAN
import Network

enum WiFi: String {
    case offline, unknown, open, wep, dynamicWEP, wpa, wpaEnterprise, mixed, mixedEnterprise
    case wpa2, wpa2Personal, wpa2Enterprise, wpa3, wpa3Personal, wpa3Enterprise, transition, owe, oweTransition

    var risk: Severity {
        switch self {
        case .offline: return .offline
        case .unknown: return .unknown
        case .open, .wep, .dynamicWEP, .wpa, .wpaEnterprise, .mixed, .mixedEnterprise: return .high
        case .transition, .owe, .oweTransition: return .caution
        case .wpa2, .wpa2Personal, .wpa2Enterprise, .wpa3, .wpa3Personal, .wpa3Enterprise: return .low
        }
    }

    static func typed(_ security: CWSecurity) -> WiFi {
        switch security {
        case .none: return .open
        case .WEP: return .wep
        case .dynamicWEP: return .dynamicWEP
        case .wpaPersonal: return .wpa
        case .wpaEnterprise: return .wpaEnterprise
        case .wpaPersonalMixed: return .mixed
        case .wpaEnterpriseMixed: return .mixedEnterprise
        case .wpa2Personal: return .wpa2Personal
        case .wpa2Enterprise: return .wpa2Enterprise
        case .wpa3Personal: return .wpa3Personal
        case .wpa3Enterprise: return .wpa3Enterprise
        case .wpa3Transition: return .transition
        case .OWE: return .owe
        case .oweTransition: return .oweTransition
        default: return .unknown
        }
    }

    static func resolve(active: Bool?, typed: WiFi, parsed: WiFi) -> WiFi {
        if active == false { return .offline }
        if typed == .unknown { return parsed }
        if parsed == .unknown || typed == parsed { return typed }
        // Preserve mixed modes even if the other API reports a negotiated version.
        if typed.risk == .high { return typed }
        if parsed.risk == .high { return parsed }
        if typed.risk == .caution { return typed }
        if parsed.risk == .caution { return parsed }
        switch (typed, parsed) {
        case (.wpa2Personal, .wpa2), (.wpa2Enterprise, .wpa2),
             (.wpa3Personal, .wpa3), (.wpa3Enterprise, .wpa3): return typed
        default: return .unknown
        }
    }
}
enum Toggle: String { case on, off, unknown }
enum Tunnel: String { case healthy, connecting, disconnected, unhealthy, missing, unknown }
enum Mode: String { case full, dnsOnly, proxy, tunnelOnly, unknown }
enum Severity: String { case low, caution, high, unknown, offline, unrated }

enum Connection: String {
    case wifi, ethernet, cellular, other, offline

    static func resolve(connected: Bool, used: [NWInterface.InterfaceType]) -> Connection {
        guard connected else { return .offline }
        // A VPN can appear before the underlying interface in preference order.
        for type in used {
            switch type {
            case .wifi: return .wifi
            case .wiredEthernet: return .ethernet
            case .cellular: return .cellular
            default: continue
            }
        }
        return .other
    }

    var icon: String {
        switch self {
        case .wifi: return "wifi"
        case .ethernet: return "cable.connector"
        case .cellular: return "antenna.radiowaves.left.and.right"
        case .other: return "network"
        case .offline: return "xmark.circle"
        }
    }
}

enum Protection: String { case active, partial, inactive, connecting, unconfirmed }

struct Checks {
    var connection: Connection = .wifi
    var wifi: WiFi = .unknown
    var firewall: Toggle = .unknown
    var stealth: Toggle = .unknown
    var tunnel: Tunnel = .unknown
    var mode: Mode = .unknown
    var full: Bool { tunnel == .healthy && mode == .full }
    var protection: Protection {
        switch tunnel {
        case .healthy: return full ? .active : mode == .unknown ? .unconfirmed : .partial
        case .connecting: return .connecting
        case .missing, .disconnected: return .inactive
        case .unhealthy, .unknown: return .unconfirmed
        }
    }
    var severity: Severity {
        switch connection {
        case .wifi: return wifi.risk
        case .offline: return .offline
        default: return .unrated
        }
    }
    var summary: String {
        "connection=\(connection.rawValue) wifi=\(wifi.rawValue) firewall=\(firewall.rawValue) stealth=\(stealth.rawValue) warp=\(tunnel.rawValue) mode=\(mode.rawValue) protection=\(protection.rawValue) result=\(severity.rawValue)"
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
        let value = field("Security", output)?.replacingOccurrences(of: "_", with: " ")
        switch value {
        case "none", "open": return .open
        case "wep": return .wep
        case "dynamic wep": return .dynamicWEP
        case "wpa", "wpa personal", "wpa psk": return .wpa
        case "wpa enterprise", "wpa eap": return .wpaEnterprise
        case "wpa/wpa2", "wpa/wpa2 personal", "wpa/wpa2 psk", "wpa wpa2 psk": return .mixed
        case "wpa/wpa2 enterprise", "wpa/wpa2 eap": return .mixedEnterprise
        case "wpa2": return .wpa2
        case "wpa2 personal", "wpa2 psk", "wpa2-psk": return .wpa2Personal
        case "wpa2 enterprise", "wpa2 eap", "wpa2 802.1x": return .wpa2Enterprise
        case "wpa3": return .wpa3
        case "wpa3 personal", "wpa3 sae", "wpa3-sae", "sae": return .wpa3Personal
        case "wpa3 enterprise", "wpa3 eap": return .wpa3Enterprise
        case "wpa2/wpa3", "wpa2/wpa3 personal", "wpa3 transition", "wpa3 sae transition",
             "wpa2 psk/wpa3 sae", "wpa2 psk wpa3 sae", "wpa2 wpa3": return .transition
        case "owe": return .owe
        case "owe transition": return .oweTransition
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

    func read(_ interface: String?, active: Bool? = nil, typed: WiFi = .unknown) -> Checks {
        var result = Checks()
        if let interface {
            let parsed = active == false ? WiFi.unknown : Parse.wifi(run(.security(interface)))
            result.wifi = WiFi.resolve(active: active, typed: typed, parsed: parsed)
        }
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
              || (old.severity != .high && now.severity == .high)
              || (old.severity == .low && now.severity != .low && now.severity != .unrated),
              date.timeIntervalSince(sent ?? .distantPast) >= 300 else { return false }
        sent = date
        return true
    }
}
