import Foundation

public enum ServerBackend: String, Codable, CaseIterable, Sendable, Identifiable {
    case rackPulseAgent
    case ssh
    case glances
    case beszel
    case netdata

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .rackPulseAgent: return "RackPulse Agent"
        case .ssh: return "SSH (Agentless)"
        case .glances: return "Glances API"
        case .beszel: return "Beszel Hub API"
        case .netdata: return "Netdata API"
        }
    }

    public var defaultPort: Int {
        switch self {
        case .rackPulseAgent: return 7311
        case .ssh: return 22
        case .glances: return 61208
        case .beszel: return 8090
        case .netdata: return 19999
        }
    }

    public var supportsNativePowerActions: Bool {
        switch self {
        case .rackPulseAgent, .ssh: return true
        case .glances, .beszel, .netdata: return false
        }
    }
}

public enum PowerPolicy: String, Codable, CaseIterable, Sendable, Identifiable {
    case twoStepWidget
    case biometricApp
    case readOnly

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .twoStepWidget: return "2-Step in Widget (Arm → Confirm)"
        case .biometricApp: return "Face ID / Touch ID in App"
        case .readOnly: return "Read-Only (Hide Power Buttons)"
        }
    }
}

public enum PowerAction: String, Codable, CaseIterable, Sendable, Identifiable {
    case reboot
    case shutdown

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .reboot: return "Reboot"
        case .shutdown: return "Shutdown"
        }
    }

    public var systemImage: String {
        switch self {
        case .reboot: return "arrow.clockwise.circle.fill"
        case .shutdown: return "power.circle.fill"
        }
    }
}

public struct SSHFallbackConfig: Codable, Equatable, Hashable, Sendable {
    public var username: String
    public var port: Int
    public var useSudo: Bool

    public init(username: String = "root", port: Int = 22, useSudo: Bool = true) {
        self.username = username
        self.port = port
        self.useSudo = useSudo
    }
}

public struct ServerProfile: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var host: String
    public var port: Int
    public var useHTTPS: Bool
    public var backend: ServerBackend
    public var username: String?
    /// Optional Beszel system ID when querying Beszel Hub PocketBase API
    public var externalSystemID: String?
    public var powerPolicy: PowerPolicy
    public var sshFallback: SSHFallbackConfig?
    public var macAddress: String?
    public var webURL: String?
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        host: String,
        port: Int? = nil,
        useHTTPS: Bool = false,
        backend: ServerBackend = .rackPulseAgent,
        username: String? = nil,
        externalSystemID: String? = nil,
        powerPolicy: PowerPolicy = .twoStepWidget,
        sshFallback: SSHFallbackConfig? = nil,
        macAddress: String? = nil,
        webURL: String? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.host = host
        self.port = port ?? backend.defaultPort
        self.useHTTPS = useHTTPS
        self.backend = backend
        self.username = username
        self.externalSystemID = externalSystemID
        self.powerPolicy = powerPolicy
        self.sshFallback = sshFallback
        self.macAddress = macAddress
        self.webURL = webURL
        self.createdAt = createdAt
    }

    public var canTriggerPower: Bool {
        guard powerPolicy != .readOnly else { return false }
        return backend.supportsNativePowerActions || sshFallback != nil
    }

    public var baseURL: URL? {
        let scheme = useHTTPS ? "https" : "http"
        var components = URLComponents()
        components.scheme = scheme
        components.host = host
        components.port = port
        return components.url
    }
}

public struct ServerSecret: Codable, Equatable, Sendable {
    public var apiToken: String?
    public var sshPassword: String?
    public var sshPrivateKeyPEM: String?

    public init(apiToken: String? = nil, sshPassword: String? = nil, sshPrivateKeyPEM: String? = nil) {
        self.apiToken = apiToken
        self.sshPassword = sshPassword
        self.sshPrivateKeyPEM = sshPrivateKeyPEM
    }
}

public enum MetricSeverity: String, Sendable {
    case normal
    case warning
    case critical

    public static func from(percent: Double) -> MetricSeverity {
        if percent >= 85 { return .critical }
        if percent >= 60 { return .warning }
        return .normal
    }
}

public struct LoadAverage: Codable, Equatable, Hashable, Sendable {
    public var one: Double
    public var five: Double
    public var fifteen: Double

    public init(one: Double, five: Double, fifteen: Double) {
        self.one = one
        self.five = five
        self.fifteen = fifteen
    }

    public var formatted: String {
        String(format: "%.2f %.2f %.2f", one, five, fifteen)
    }
}

public struct DiskVolume: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String { device + ":" + mount }
    public var mount: String
    public var device: String
    public var fsType: String
    public var usedBytes: UInt64
    public var totalBytes: UInt64
    public var usedPercent: Double
    public var health: String?
    public var tempCelsius: Double?

    enum CodingKeys: String, CodingKey {
        case mount, device
        case fsType = "fstype"
        case usedBytes = "used_bytes"
        case totalBytes = "total_bytes"
        case usedPercent = "used_percent"
        case health
        case tempCelsius = "temp_c"
    }

    public init(
        mount: String,
        device: String,
        fsType: String,
        usedBytes: UInt64,
        totalBytes: UInt64,
        usedPercent: Double,
        health: String? = nil,
        tempCelsius: Double? = nil
    ) {
        self.mount = mount
        self.device = device
        self.fsType = fsType
        self.usedBytes = usedBytes
        self.totalBytes = totalBytes
        self.usedPercent = usedPercent
        self.health = health
        self.tempCelsius = tempCelsius
    }
}

public struct SystemInfo: Codable, Equatable, Hashable, Sendable {
    public var os: String?
    public var platform: String?
    public var kernel: String?
    public var cpuModel: String?
    public var cpuCores: Int?
    public var swapUsedBytes: UInt64
    public var swapTotalBytes: UInt64

    enum CodingKeys: String, CodingKey {
        case os, platform, kernel
        case cpuModel = "cpu_model"
        case cpuCores = "cpu_cores"
        case swapUsedBytes = "swap_used_bytes"
        case swapTotalBytes = "swap_total_bytes"
    }

    public init(
        os: String? = nil,
        platform: String? = nil,
        kernel: String? = nil,
        cpuModel: String? = nil,
        cpuCores: Int? = nil,
        swapUsedBytes: UInt64 = 0,
        swapTotalBytes: UInt64 = 0
    ) {
        self.os = os
        self.platform = platform
        self.kernel = kernel
        self.cpuModel = cpuModel
        self.cpuCores = cpuCores
        self.swapUsedBytes = swapUsedBytes
        self.swapTotalBytes = swapTotalBytes
    }
}

public enum HistoryWindow: String, Codable, CaseIterable, Identifiable, Sendable {
    case m15 = "15m"
    case h1 = "1h"
    case h6 = "6h"
    case h24 = "24h"

    public var id: String { rawValue }
}

public struct HistoryPoint: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: Date { timestamp }
    public var timestamp: Date
    public var cpuPercent: Double
    public var ramPercent: Double
    public var diskPercent: Double
    public var cpuTempCelsius: Double?
    public var netRxBytesPerSec: UInt64?
    public var netTxBytesPerSec: UInt64?

    enum CodingKeys: String, CodingKey {
        case timestamp
        case cpuPercent = "cpu_percent"
        case ramPercent = "ram_percent"
        case diskPercent = "disk_percent"
        case cpuTempCelsius = "cpu_temp_c"
        case netRxBytesPerSec = "net_rx_bytes_per_sec"
        case netTxBytesPerSec = "net_tx_bytes_per_sec"
    }

    public init(
        timestamp: Date,
        cpuPercent: Double,
        ramPercent: Double,
        diskPercent: Double,
        cpuTempCelsius: Double? = nil,
        netRxBytesPerSec: UInt64? = nil,
        netTxBytesPerSec: UInt64? = nil
    ) {
        self.timestamp = timestamp
        self.cpuPercent = cpuPercent
        self.ramPercent = ramPercent
        self.diskPercent = diskPercent
        self.cpuTempCelsius = cpuTempCelsius
        self.netRxBytesPerSec = netRxBytesPerSec
        self.netTxBytesPerSec = netTxBytesPerSec
    }
}

public struct ServerMetrics: Codable, Equatable, Hashable, Sendable {
    public var serverID: UUID
    public var timestamp: Date
    public var isOnline: Bool
    public var latencyMs: Int?
    public var cpuUsagePercent: Double
    public var cpuTempCelsius: Double?
    public var loadAverage: LoadAverage?
    public var ramUsedBytes: UInt64
    public var ramTotalBytes: UInt64
    public var diskUsedBytes: UInt64
    public var diskTotalBytes: UInt64
    public var netRxBytesPerSec: UInt64?
    public var netTxBytesPerSec: UInt64?
    public var uptimeSeconds: UInt64?
    public var disks: [DiskVolume]?
    public var systemInfo: SystemInfo?
    public var internetOnline: Bool?
    public var internetLatencyMs: Int?
    public var errorMessage: String?

    public init(
        serverID: UUID,
        timestamp: Date = Date(),
        isOnline: Bool = true,
        latencyMs: Int? = nil,
        cpuUsagePercent: Double = 0,
        cpuTempCelsius: Double? = nil,
        loadAverage: LoadAverage? = nil,
        ramUsedBytes: UInt64 = 0,
        ramTotalBytes: UInt64 = 0,
        diskUsedBytes: UInt64 = 0,
        diskTotalBytes: UInt64 = 0,
        netRxBytesPerSec: UInt64? = nil,
        netTxBytesPerSec: UInt64? = nil,
        uptimeSeconds: UInt64? = nil,
        disks: [DiskVolume]? = nil,
        systemInfo: SystemInfo? = nil,
        internetOnline: Bool? = nil,
        internetLatencyMs: Int? = nil,
        errorMessage: String? = nil
    ) {
        self.serverID = serverID
        self.timestamp = timestamp
        self.isOnline = isOnline
        self.latencyMs = latencyMs
        self.cpuUsagePercent = min(max(cpuUsagePercent, 0), 100)
        self.cpuTempCelsius = cpuTempCelsius
        self.loadAverage = loadAverage
        self.ramUsedBytes = ramUsedBytes
        self.ramTotalBytes = ramTotalBytes
        self.diskUsedBytes = diskUsedBytes
        self.diskTotalBytes = diskTotalBytes
        self.netRxBytesPerSec = netRxBytesPerSec
        self.netTxBytesPerSec = netTxBytesPerSec
        self.uptimeSeconds = uptimeSeconds
        self.disks = disks
        self.systemInfo = systemInfo
        self.internetOnline = internetOnline
        self.internetLatencyMs = internetLatencyMs
        self.errorMessage = errorMessage
    }

    public var ramUsagePercent: Double {
        guard ramTotalBytes > 0 else { return 0 }
        return min(max((Double(ramUsedBytes) / Double(ramTotalBytes)) * 100.0, 0), 100)
    }

    public var diskUsagePercent: Double {
        guard diskTotalBytes > 0 else { return 0 }
        return min(max((Double(diskUsedBytes) / Double(diskTotalBytes)) * 100.0, 0), 100)
    }

    /// Aggregate used bytes across all mounted disks (falls back to primary disk when `disks` is unavailable).
    public var totalDiskUsedBytes: UInt64 {
        guard let disks, !disks.isEmpty else { return diskUsedBytes }
        return disks.reduce(0) { $0 + $1.usedBytes }
    }

    /// Aggregate total capacity across all mounted disks (falls back to primary disk when `disks` is unavailable).
    public var totalDiskTotalBytes: UInt64 {
        guard let disks, !disks.isEmpty else { return diskTotalBytes }
        return disks.reduce(0) { $0 + $1.totalBytes }
    }

    public var totalDiskUsagePercent: Double {
        let total = totalDiskTotalBytes
        guard total > 0 else { return diskUsagePercent }
        return min(max((Double(totalDiskUsedBytes) / Double(total)) * 100.0, 0), 100)
    }

    /// Returns disk stats for a specific selected mount point, or the aggregate across all disks if `mount == nil`.
    public func diskStats(forMount mount: String?) -> (used: UInt64, total: UInt64, percent: Double, mountLabel: String?) {
        if let mount, let match = disks?.first(where: { $0.mount == mount }) {
            return (match.usedBytes, match.totalBytes, match.usedPercent, match.mount)
        }
        return (totalDiskUsedBytes, totalDiskTotalBytes, totalDiskUsagePercent, nil)
    }

    public static func offline(serverID: UUID, error: String) -> ServerMetrics {
        ServerMetrics(
            serverID: serverID,
            timestamp: Date(),
            isOnline: false,
            errorMessage: error
        )
    }

    public static func sample(serverID: UUID = UUID()) -> ServerMetrics {
        ServerMetrics(
            serverID: serverID,
            timestamp: Date(),
            isOnline: true,
            latencyMs: 14,
            cpuUsagePercent: 34.5,
            cpuTempCelsius: 48.2,
            loadAverage: LoadAverage(one: 0.72, five: 0.65, fifteen: 0.58),
            ramUsedBytes: 6_871_947_673,
            ramTotalBytes: 17_179_869_184,
            diskUsedBytes: 128_849_018_880,
            diskTotalBytes: 256_000_000_000,
            netRxBytesPerSec: 1_450_000,
            netTxBytesPerSec: 420_000,
            uptimeSeconds: 1_245_600
        )
    }
}

public struct PowerArmState: Codable, Equatable, Sendable {
    public static let defaultTTL: TimeInterval = 8.0

    public var serverID: UUID
    public var action: PowerAction
    public var armedAt: Date
    public var ttl: TimeInterval

    public init(serverID: UUID, action: PowerAction, armedAt: Date = Date(), ttl: TimeInterval = defaultTTL) {
        self.serverID = serverID
        self.action = action
        self.armedAt = armedAt
        self.ttl = ttl
    }

    public func isExpired(at now: Date = Date()) -> Bool {
        now.timeIntervalSince(armedAt) > ttl
    }

    public func matches(serverID: UUID, action: PowerAction, at now: Date = Date()) -> Bool {
        self.serverID == serverID && self.action == action && !isExpired(at: now)
    }
}

public enum MetricsFormatter {
    public static func formatBytes(_ bytes: UInt64) -> String {
        let gb = Double(bytes) / 1_073_741_824.0
        if gb >= 1000 {
            return String(format: "%.1f TB", gb / 1024.0)
        }
        if gb >= 10 {
            return String(format: "%.0f GB", gb)
        }
        if gb >= 1 {
            return String(format: "%.1f GB", gb)
        }
        let mb = Double(bytes) / 1_048_576.0
        if mb >= 1 {
            return String(format: "%.0f MB", mb)
        }
        return String(format: "%.0f KB", Double(bytes) / 1024.0)
    }

    public static func formatRate(_ bytesPerSec: UInt64, inBits: Bool = false) -> String {
        if inBits {
            let bits = Double(bytesPerSec) * 8.0
            let mbps = bits / 1_000_000.0
            if mbps >= 1 {
                return String(format: "%.1f Mbps", mbps)
            }
            return String(format: "%.0f Kbps", bits / 1_000.0)
        }
        let mb = Double(bytesPerSec) / 1_048_576.0
        if mb >= 1 {
            return String(format: "%.1f MB/s", mb)
        }
        let kb = Double(bytesPerSec) / 1024.0
        if kb >= 1 {
            return String(format: "%.0f KB/s", kb)
        }
        return "\(bytesPerSec) B/s"
    }

    public static func formatTemp(_ celsius: Double, fahrenheit: Bool = false) -> String {
        if fahrenheit {
            let f = celsius * 9.0 / 5.0 + 32.0
            return String(format: "%.0f°F", f)
        }
        return String(format: "%.0f°C", celsius)
    }

    public static func formatUptime(_ seconds: UInt64) -> String {
        let days = seconds / 86_400
        let hours = (seconds % 86_400) / 3_600
        let minutes = (seconds % 3_600) / 60
        if days > 0 {
            return "\(days)d \(hours)h"
        }
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        }
        return "\(minutes)m"
    }
}
