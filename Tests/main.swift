import Foundation

var count = 0
func check(_ value: Bool, line: Int = #line) {
    guard value else { fatalError("Failed at line \(line)") }
    count += 1
}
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
check(green.severity == .passed)
check(good.protect() == .ready)
check(Parse.wifi("Security : NONE") == .open)
check(Parse.wifi("Security : WEP") == .weak)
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
check(absent.read("en0").severity == .risk)
check(absent.protect() == .setup)
check(GuardService(run: { _ in nil }, missing: { false }).read(nil).severity == .warning)
var altered = green
altered.firewall = .off
check(altered.severity == .warning)
altered = green
altered.stealth = .off
check(altered.severity == .warning)
altered = green
altered.mode = .dnsOnly
check(altered.severity == .warning)
altered.wifi = .open
altered.tunnel = .disconnected
check(altered.severity == .risk)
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
