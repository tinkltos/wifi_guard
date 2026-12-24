import Foundation
import CoreWLAN
import AppKit

var count = 0
func check(_ value: Bool, line: Int = #line) {
    guard value else { fatalError("Failed at line \(line)") }
    count += 1
}
check(Connection.resolve(connected: true, used: [.wifi]) == .wifi)
check(Connection.resolve(connected: true, used: [.other, .wiredEthernet, .wifi]) == .ethernet)
check(Connection.resolve(connected: true, used: [.wifi, .wiredEthernet]) == .wifi)
check(Connection.resolve(connected: false, used: [.wifi]) == .offline)
check(Connection.resolve(connected: true, used: [.other]) == .other)
check(Connection.resolve(connected: true, used: [.cellular]) == .cellular)
for link in [Connection.wifi, .ethernet, .cellular, .offline, .other] {
    check(NSImage(systemSymbolName: link.icon, accessibilityDescription: nil) != nil)
}
var switched = Checks(wifi: .wpa2Personal, tunnel: .healthy, mode: .full)
var switchAlerts = LossMonitor()
check(!switchAlerts.update(switched, enabled: true))
switched.connection = .ethernet
check(switched.severity == .unrated && switched.protection == .active)
check(!switchAlerts.update(switched, enabled: true))
switched.tunnel = .disconnected
check(switchAlerts.update(switched, enabled: true))
switched.connection = .wifi
check(switched.severity == .low && switched.protection == .inactive)
let connected = "Status update: Connected\nNetwork: healthy"
let disconnected = "Status update: Disconnected"
let full = "(default)\tMode: Warp"
let dns = "(user) Mode: Doh"
let good = GuardService(run: {
    switch $0 {
    case .security("en4"): return "  Security : WPA2 Personal"
    case .firewall: return "Firewall is enabled. (State = 1)"
    case .stealth: return "Firewall stealth mode is on"
    case .status: return connected
    case .settings: return full
    default: fatalError()
    }
}, missing: { false })
let green = good.read("en4")
check(green.severity == .low)
check(green.protection == .active)
check(Checks(wifi: .open, tunnel: .healthy, mode: .full).protection == .active)
check(Checks(wifi: .wpa2Personal, tunnel: .disconnected, mode: .full).protection == .inactive)
check(Checks(tunnel: .missing).protection == .inactive)
check(Checks(tunnel: .connecting).protection == .connecting)
check(Checks(tunnel: .healthy).protection == .unconfirmed)
check(Checks(tunnel: .unhealthy, mode: .full).protection == .unconfirmed)
check(Checks().protection == .unconfirmed)
for mode in [Mode.dnsOnly, .proxy, .tunnelOnly] {
    check(Checks(tunnel: .healthy, mode: mode).protection == .partial)
}
check(good.protect() == .ready)
check(Parse.wifi("Security : NONE") == .open)
check(Parse.wifi("Security : WEP") == .wep)
check(Parse.wifi("Security : WPA3-ish") == .unknown)
check(Parse.wifi("Security : NONE\nSecurity : WPA3") == .unknown)
check(Parse.firewall("Firewall is disabled. (State = 0)") == .off)
check(Parse.stealth("Firewall stealth mode is off") == .off)
check(Parse.mode("Other Mode: Warp") == .unknown)
check(Parse.mode("Mode: WarpProxy") == .proxy)
check(Parse.mode("Mode: TunnelOnly") == .tunnelOnly)
check(Parse.mode("Mode: Warp+Doh") == .full)
check(Parse.mode(dns) == .dnsOnly)
check(Parse.mode(full + "\n" + dns) == .unknown)
check(Parse.tunnel("Status update: Connected") == .unknown)
check(Parse.tunnel("Status update: Connected\nNetwork: unhealthy") == .unhealthy)
check(Parse.tunnel("Status update: Connecting") == .connecting)
let absent = GuardService(run: { cmd in
    if case .security = cmd { return "Security : NONE" }
    if cmd == .firewall || cmd == .stealth { return nil }
    fatalError()
}, missing: { true })
check(absent.read("en0").severity == .high)
check(absent.protect() == .setup)
check(GuardService(run: { _ in nil }, missing: { false }).read(nil).severity == .unknown)
var altered = green
altered.firewall = .off
check(altered.severity == .low)
altered = green
altered.stealth = .off
check(altered.severity == .low)
altered = green
altered.mode = .dnsOnly
check(altered.severity == .low)
altered.wifi = .open
altered.tunnel = .disconnected
check(altered.severity == .high)
let protocols: [(CWSecurity, String, WiFi, Severity)] = [
    (.none, "NONE", .open, .high), (.WEP, "WEP", .wep, .high),
    (.dynamicWEP, "Dynamic WEP", .dynamicWEP, .high),
    (.wpaPersonal, "WPA_PSK", .wpa, .high), (.wpaEnterprise, "WPA_EAP", .wpaEnterprise, .high),
    (.wpaPersonalMixed, "WPA/WPA2", .mixed, .high),
    (.wpaEnterpriseMixed, "WPA/WPA2 Enterprise", .mixedEnterprise, .high),
    (.wpa2Personal, "WPA2_PSK", .wpa2Personal, .low),
    (.wpa2Enterprise, "WPA2_EAP", .wpa2Enterprise, .low),
    (.wpa3Personal, "WPA3_SAE", .wpa3Personal, .low),
    (.wpa3Enterprise, "WPA3_EAP", .wpa3Enterprise, .low),
    (.wpa3Transition, "WPA3_TRANSITION", .transition, .caution),
    (.OWE, "OWE", .owe, .caution), (.oweTransition, "OWE_TRANSITION", .oweTransition, .caution),
    (.unknown, "unrecognized", .unknown, .unknown)
]
for (typed, token, expected, risk) in protocols {
    check(WiFi.typed(typed) == expected)
    check(Parse.wifi("Security : " + token) == expected)
    check(expected.risk == risk)
    check(WiFi.resolve(active: true, typed: expected, parsed: .unknown) == expected)
    check(WiFi.resolve(active: true, typed: .unknown, parsed: expected) == expected)
    var protected = green
    protected.wifi = expected
    check(protected.severity == risk && Checks(wifi: expected).severity == risk)
}
check(WiFi.resolve(active: false, typed: .wpa3Personal, parsed: .wpa3) == .offline)
check(WiFi.resolve(active: nil, typed: .unknown, parsed: .unknown) == .unknown)
check(WiFi.resolve(active: true, typed: .transition, parsed: .wpa2Personal) == .transition)
check(WiFi.resolve(active: true, typed: .wpa2Personal, parsed: .wpa3) == .unknown)
check(WiFi.resolve(active: true, typed: .wpa2Personal, parsed: .open) == .open)
for key in [\Checks.firewall, \Checks.stealth] {
    var monitor = LossMonitor()
    var loss = green
    loss[keyPath: key] = .off
    check(!monitor.update(green, enabled: true))
    check(monitor.update(loss, enabled: true))
}
var alert = LossMonitor()
let start = Date()
check(!alert.update(green, enabled: true, at: start))
check(alert.update(altered, enabled: true, at: start))
check(!alert.update(altered, enabled: true, at: start))
check(!alert.update(green, enabled: true, at: start))
check(!alert.update(altered, enabled: true, at: start))
check(!alert.update(green, enabled: true, at: start))
check(!alert.update(altered, enabled: false, at: start.addingTimeInterval(400)))
var open = green
open.wifi = .open
check(!alert.update(open, enabled: true))
check(alert.update(altered, enabled: true, at: start.addingTimeInterval(500)))

func scenario(_ steps: [(Command, String?)], _ expected: Outcome) {
    var remaining = steps
    let service = GuardService(run: { cmd in
        let step = remaining.removeFirst()
        check(step.0 == cmd)
        return step.1
    }, missing: { false })
    check(service.protect() == expected && remaining.isEmpty)
}
let partial: [(Command, String?)] = [(.settings, dns), (.status, disconnected)]
scenario(partial + [(.setFull,nil)], .failed)
scenario(partial + [(.setFull,""), (.settings,dns)], .failed)
scenario(partial + [(.setFull,""), (.settings,full), (.status,connected)], .ready)
scenario(partial + [(.setFull,""), (.settings,full), (.status,disconnected), (.connect,"")], .waiting)
scenario([(.settings,full), (.status,disconnected), (.connect,nil)], .failed)
scenario([(.settings,full), (.status,"Status update: Connecting")], .waiting)
scenario([(.settings,nil), (.status,connected)], .failed)
scenario([(.settings,full), (.status,nil)], .failed)
let sleeper = Process()
sleeper.executableURL = URL(fileURLWithPath: "/bin/sleep")
sleeper.arguments = ["5"]
check(Local.capture(sleeper, timeout: 0.1) == nil && !sleeper.isRunning)
let failure = Process()
failure.executableURL = URL(fileURLWithPath: "/usr/bin/false")
check(Local.capture(failure) == nil)
print("\(count) checks passed")
