import Foundation

public protocol SSHTransport: Sendable {
    func execute(
        command: String,
        host: String,
        port: Int,
        username: String,
        secret: ServerSecret?
    ) async throws -> String
}

public enum DefaultSSHTransport {
    public static func make() -> any SSHTransport {
        #if os(macOS)
        return ProcessSSHTransport()
        #else
        return UnconfiguredSSHTransport()
        #endif
    }
}

public struct UnconfiguredSSHTransport: SSHTransport, Sendable {
    public init() {}
    public func execute(command: String, host: String, port: Int, username: String, secret: ServerSecret?) async throws -> String {
        throw ProviderError.transportError("iOS SSH transport requires CitadelSwiftNIO integration in Xcode build.")
    }
}

#if os(macOS)
/// Built-in macOS SSH transport using `/usr/bin/ssh` with strict timeouts and BatchMode.
public struct ProcessSSHTransport: SSHTransport, Sendable {
    public init() {}

    public func execute(
        command: String,
        host: String,
        port: Int,
        username: String,
        secret: ServerSecret?
    ) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/ssh")

            var args = [
                "-o", "BatchMode=yes",
                "-o", "ConnectTimeout=6",
                "-o", "StrictHostKeyChecking=accept-new",
                "-p", "\(port)"
            ]

            var tempKeyURL: URL?
            if let keyPEM = secret?.sshPrivateKeyPEM, !keyPEM.isEmpty {
                let url = FileManager.default.temporaryDirectory
                    .appendingPathComponent("rp_key_\(UUID().uuidString)")
                do {
                    try keyPEM.write(to: url, atomically: true, encoding: .utf8)
                    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
                    tempKeyURL = url
                    args.append(contentsOf: ["-i", url.path])
                } catch {
                    continuation.resume(throwing: ProviderError.transportError(error.localizedDescription))
                    return
                }
            }

            args.append("\(username)@\(host)")
            args.append(command)
            process.arguments = args

            let stdoutPipe = Pipe()
            let stderrPipe = Pipe()
            process.standardOutput = stdoutPipe
            process.standardError = stderrPipe

            let keyToDelete = tempKeyURL
            process.terminationHandler = { proc in
                if let keyToDelete {
                    try? FileManager.default.removeItem(at: keyToDelete)
                }
                let outData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
                let errData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
                let out = String(data: outData, encoding: .utf8) ?? ""
                let err = String(data: errData, encoding: .utf8) ?? ""
                if proc.terminationStatus == 0 {
                    continuation.resume(returning: out)
                } else {
                    continuation.resume(throwing: ProviderError.transportError(err.isEmpty ? "SSH exited with status \(proc.terminationStatus)" : err.trimmingCharacters(in: .whitespacesAndNewlines)))
                }
            }

            do {
                try process.run()
            } catch {
                if let tempKeyURL {
                    try? FileManager.default.removeItem(at: tempKeyURL)
                }
                continuation.resume(throwing: ProviderError.transportError(error.localizedDescription))
            }
        }
    }
}
#endif

public struct SSHProvider: ServerProvider, Sendable {
    private let transport: any SSHTransport

    /// Single batched Linux telemetry script to minimize SSH round-trips.
    public static let telemetryCommand = """
    sh -c '
    read _ u1 n1 s1 i1 w1 q1 sq1 st1 _ < /proc/stat
    sleep 0.2
    read _ u2 n2 s2 i2 w2 q2 sq2 st2 _ < /proc/stat
    t1=$((u1+n1+s1+i1+w1+q1+sq1+st1)); t2=$((u2+n2+s2+i2+w2+q2+sq2+st2))
    id1=$((i1+w1)); id2=$((i2+w2))
    dt=$((t2-t1)); di=$((id2-id1))
    cpu=0; [ "$dt" -gt 0 ] && cpu=$(awk "BEGIN {printf \\"%.1f\\", (($dt-$di)*100)/$dt}")
    echo "CPU=$cpu"
    awk "/MemTotal:/ {t=\\$2} /MemAvailable:/ {a=\\$2} END {printf \\"RAM_USED=%d\\nRAM_TOTAL=%d\\n\\", (t-a)*1024, t*1024}" /proc/meminfo
    df -B1 / | awk "NR==2 {printf \\"DISK_USED=%s\\nDISK_TOTAL=%s\\n\\", \\$3, \\$2}"
    awk "{printf \\"LOAD=%s %s %s\\n\\", \\$1, \\$2, \\$3}" /proc/loadavg
    awk "{printf \\"UPTIME=%d\\n\\", \\$1}" /proc/uptime
    if [ -r /sys/class/thermal/thermal_zone0/temp ]; then
      awk "{printf \\"TEMP=%.1f\\n\\", \\$1/1000}" /sys/class/thermal/thermal_zone0/temp
    fi
    '
    """

    public init(transport: any SSHTransport = DefaultSSHTransport.make()) {
        self.transport = transport
    }

    public func fetchMetrics(for server: ServerProfile, secret: ServerSecret?) async throws -> ServerMetrics {
        let username = server.username?.isEmpty == false ? server.username! : "root"
        let start = Date()
        let output = try await transport.execute(
            command: Self.telemetryCommand,
            host: server.host,
            port: server.port,
            username: username,
            secret: secret
        )
        let latencyMs = Int(Date().timeIntervalSince(start) * 1000)
        return try LinuxMetricsParser.parse(output: output, serverID: server.id, latencyMs: latencyMs)
    }

    public func executePowerAction(_ action: PowerAction, for server: ServerProfile, secret: ServerSecret?) async throws {
        let username = server.username?.isEmpty == false ? server.username! : "root"
        let useSudo = server.sshFallback?.useSudo ?? (username != "root")
        let prefix = useSudo ? "sudo -n " : ""
        let cmd: String
        switch action {
        case .reboot:
            cmd = "\(prefix)reboot"
        case .shutdown:
            cmd = "\(prefix)shutdown -h now"
        }
        _ = try await transport.execute(
            command: cmd,
            host: server.host,
            port: server.port,
            username: username,
            secret: secret
        )
    }
}

public enum LinuxMetricsParser {
    public static func parse(output: String, serverID: UUID, latencyMs: Int? = nil) throws -> ServerMetrics {
        var values: [String: String] = [:]
        for line in output.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: "=", maxSplits: 1)
            if parts.count == 2 {
                values[String(parts[0]).trimmingCharacters(in: .whitespaces)] =
                    String(parts[1]).trimmingCharacters(in: .whitespaces)
            }
        }

        guard let cpuStr = values["CPU"], let cpu = Double(cpuStr),
              let ramUsed = values["RAM_USED"].flatMap(UInt64.init),
              let ramTotal = values["RAM_TOTAL"].flatMap(UInt64.init),
              let diskUsed = values["DISK_USED"].flatMap(UInt64.init),
              let diskTotal = values["DISK_TOTAL"].flatMap(UInt64.init) else {
            throw ProviderError.parsingFailed("Incomplete SSH telemetry output")
        }

        var loadAvg: LoadAverage?
        if let loadStr = values["LOAD"] {
            let nums = loadStr.split(separator: " ").compactMap { Double($0) }
            if nums.count >= 3 {
                loadAvg = LoadAverage(one: nums[0], five: nums[1], fifteen: nums[2])
            }
        }

        return ServerMetrics(
            serverID: serverID,
            timestamp: Date(),
            isOnline: true,
            latencyMs: latencyMs,
            cpuUsagePercent: cpu,
            cpuTempCelsius: values["TEMP"].flatMap(Double.init),
            loadAverage: loadAvg,
            ramUsedBytes: ramUsed,
            ramTotalBytes: ramTotal,
            diskUsedBytes: diskUsed,
            diskTotalBytes: diskTotal,
            netRxBytesPerSec: values["NET_RX"].flatMap(UInt64.init),
            netTxBytesPerSec: values["NET_TX"].flatMap(UInt64.init),
            uptimeSeconds: values["UPTIME"].flatMap(UInt64.init)
        )
    }
}
