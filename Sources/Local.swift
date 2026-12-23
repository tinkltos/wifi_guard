import Foundation
import CoreWLAN

enum Local {
    static let warp = "/Applications/Cloudflare WARP.app/Contents/Resources/warp-cli"
    static let firewall = "/usr/libexec/ApplicationFirewall/socketfilterfw"
    static let service = GuardService(run: execute, missing: { !FileManager.default.fileExists(atPath: warp) })

    static func read() -> Checks {
        service.read(CWWiFiClient.shared().interface()?.interfaceName)
    }

    static func execute(_ command: Command) -> String? {
        let path: String
        let args: [String]
        switch command {
        case .security(let name):
            guard name.range(of: #"^en[0-9]+$"#, options: .regularExpression) != nil else { return nil }
            path = "/usr/sbin/ipconfig"; args = ["getsummary", name]
        case .firewall: path = firewall; args = ["--getglobalstate"]
        case .stealth: path = firewall; args = ["--getstealthmode"]
        case .settings: path = warp; args = ["settings"]
        case .status: path = warp; args = ["status"]
        case .setFull: path = warp; args = ["mode", "warp"]
        case .connect: path = warp; args = ["connect"]
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = args
        return capture(process)
    }

    static func capture(_ process: Process, timeout: Double = 3) -> String? {
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        process.environment = ["LC_ALL": "C", "PATH": "/usr/bin:/bin:/usr/sbin:/sbin"]
        let done = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in done.signal() }
        do { try process.run() } catch { return nil }
        // Drain concurrently so a large settings response cannot fill the pipe.
        let reader = Reader()
        let drained = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .utility).async {
            defer { drained.signal() }
            let handle = pipe.fileHandleForReading
            var data = Data()
            while let chunk = try? handle.read(upToCount: 8192), !chunk.isEmpty {
                data.append(chunk)
                if data.count > 262144 { try? handle.close(); return }
            }
            reader.value = String(data: data, encoding: .utf8)
        }
        let deadline = DispatchTime.now() + timeout
        if done.wait(timeout: deadline) == .timedOut {
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            _ = done.wait(timeout: .now() + 0.5)
            return nil
        }
        guard process.terminationStatus == 0, drained.wait(timeout: deadline) == .success else { return nil }
        return reader.value
    }
    private final class Reader { var value: String? }
}
