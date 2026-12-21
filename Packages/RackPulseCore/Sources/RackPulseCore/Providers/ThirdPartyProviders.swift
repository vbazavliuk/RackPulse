import Foundation

// MARK: - Glances API v4 Adapter

public struct GlancesProvider: ServerProvider, Sendable {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func fetchMetrics(for server: ServerProfile, secret: ServerSecret?) async throws -> ServerMetrics {
        guard let baseURL = server.baseURL else { throw ProviderError.invalidURL }
        let url = baseURL.appendingPathComponent("api/4/all")

        var request = URLRequest(url: url, timeoutInterval: 8)
        if let token = secret?.apiToken, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let start = Date()
        let (data, response) = try await session.data(for: request)
        let latencyMs = Int(Date().timeIntervalSince(start) * 1000)

        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw ProviderError.httpError(statusCode: (response as? HTTPURLResponse)?.statusCode ?? 0, message: "Glances request failed")
        }
        return try Self.parse(data: data, serverID: server.id, latencyMs: latencyMs)
    }

    public func executePowerAction(_ action: PowerAction, for server: ServerProfile, secret: ServerSecret?) async throws {
        throw ProviderError.unsupportedPowerAction
    }

    public static func parse(data: Data, serverID: UUID, latencyMs: Int? = nil) throws -> ServerMetrics {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ProviderError.parsingFailed("Invalid Glances JSON root")
        }

        let cpuDict = root["cpu"] as? [String: Any]
        let cpuTotal = (cpuDict?["total"] as? Double) ?? 0

        let memDict = root["mem"] as? [String: Any]
        let ramUsed = UInt64((memDict?["used"] as? NSNumber)?.uint64Value ?? 0)
        let ramTotal = UInt64((memDict?["total"] as? NSNumber)?.uint64Value ?? 0)

        var diskUsed: UInt64 = 0
        var diskTotal: UInt64 = 0
        if let fsList = root["fs"] as? [[String: Any]] {
            let primary = fsList.first(where: { ($0["mnt_point"] as? String) == "/" }) ?? fsList.first
            diskUsed = (primary?["used"] as? NSNumber)?.uint64Value ?? 0
            diskTotal = (primary?["size"] as? NSNumber)?.uint64Value ?? 0
        }

        var loadAvg: LoadAverage?
        if let load = root["load"] as? [String: Any],
           let l1 = load["min1"] as? Double,
           let l5 = load["min5"] as? Double,
           let l15 = load["min15"] as? Double {
            loadAvg = LoadAverage(one: l1, five: l5, fifteen: l15)
        }

        var tempC: Double?
        if let sensors = root["sensors"] as? [[String: Any]] {
            tempC = sensors.first(where: { ($0["type"] as? String) == "temperature_core" })?["value"] as? Double
                ?? sensors.first?["value"] as? Double
        }

        var rx: UInt64?
        var tx: UInt64?
        if let nets = root["network"] as? [[String: Any]] {
            let active = nets.filter { ($0["interface_name"] as? String) != "lo" }
            if !active.isEmpty {
                rx = active.reduce(0) { $0 + (($1["bytes_recv_rate_per_sec"] as? NSNumber)?.uint64Value ?? 0) }
                tx = active.reduce(0) { $0 + (($1["bytes_sent_rate_per_sec"] as? NSNumber)?.uint64Value ?? 0) }
            }
        }

        return ServerMetrics(
            serverID: serverID,
            timestamp: Date(),
            isOnline: true,
            latencyMs: latencyMs,
            cpuUsagePercent: cpuTotal,
            cpuTempCelsius: tempC,
            loadAverage: loadAvg,
            ramUsedBytes: ramUsed,
            ramTotalBytes: ramTotal,
            diskUsedBytes: diskUsed,
            diskTotalBytes: diskTotal,
            netRxBytesPerSec: rx,
            netTxBytesPerSec: tx
        )
    }
}

// MARK: - Beszel Hub (PocketBase) Adapter

public struct BeszelProvider: ServerProvider, Sendable {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func fetchMetrics(for server: ServerProfile, secret: ServerSecret?) async throws -> ServerMetrics {
        guard let baseURL = server.baseURL else { throw ProviderError.invalidURL }
        let systemID = server.externalSystemID ?? server.name
        let url = baseURL.appendingPathComponent("api/collections/systems/records/\(systemID)")

        var request = URLRequest(url: url, timeoutInterval: 8)
        if let token = secret?.apiToken, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let start = Date()
        let (data, response) = try await session.data(for: request)
        let latencyMs = Int(Date().timeIntervalSince(start) * 1000)

        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw ProviderError.httpError(statusCode: (response as? HTTPURLResponse)?.statusCode ?? 0, message: "Beszel request failed")
        }
        return try Self.parse(data: data, serverID: server.id, latencyMs: latencyMs)
    }

    public func executePowerAction(_ action: PowerAction, for server: ServerProfile, secret: ServerSecret?) async throws {
        throw ProviderError.unsupportedPowerAction
    }

    public static func parse(data: Data, serverID: UUID, latencyMs: Int? = nil) throws -> ServerMetrics {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let info = root["info"] as? [String: Any] else {
            throw ProviderError.parsingFailed("Invalid Beszel system record JSON")
        }

        let status = (root["status"] as? String) ?? "up"
        let cpu = (info["cpu"] as? Double) ?? 0
        let memPct = (info["mp"] as? Double) ?? 0
        let memTotalGB = (info["m"] as? Double) ?? 0
        let diskPct = (info["dp"] as? Double) ?? 0
        let diskTotalGB = (info["d"] as? Double) ?? 0
        let tempC = info["t"] as? Double
        let uptime = (info["u"] as? NSNumber)?.uint64Value

        let bytesPerGB = 1_073_741_824.0
        let ramTotal = UInt64(memTotalGB * bytesPerGB)
        let ramUsed = UInt64(Double(ramTotal) * (memPct / 100.0))
        let diskTotal = UInt64(diskTotalGB * bytesPerGB)
        let diskUsed = UInt64(Double(diskTotal) * (diskPct / 100.0))

        return ServerMetrics(
            serverID: serverID,
            timestamp: Date(),
            isOnline: status.lowercased() == "up",
            latencyMs: latencyMs,
            cpuUsagePercent: cpu,
            cpuTempCelsius: tempC,
            ramUsedBytes: ramUsed,
            ramTotalBytes: ramTotal,
            diskUsedBytes: diskUsed,
            diskTotalBytes: diskTotal,
            uptimeSeconds: uptime
        )
    }
}

// MARK: - Netdata API v1 Adapter

public struct NetdataProvider: ServerProvider, Sendable {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func fetchMetrics(for server: ServerProfile, secret: ServerSecret?) async throws -> ServerMetrics {
        guard let baseURL = server.baseURL else { throw ProviderError.invalidURL }
        var components = URLComponents(url: baseURL.appendingPathComponent("api/v1/allmetrics"), resolvingAgainstBaseURL: false)
        components?.queryItems = [URLQueryItem(name: "format", value: "json")]
        guard let url = components?.url else { throw ProviderError.invalidURL }

        var request = URLRequest(url: url, timeoutInterval: 8)
        if let token = secret?.apiToken, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let start = Date()
        let (data, response) = try await session.data(for: request)
        let latencyMs = Int(Date().timeIntervalSince(start) * 1000)

        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw ProviderError.httpError(statusCode: (response as? HTTPURLResponse)?.statusCode ?? 0, message: "Netdata request failed")
        }
        return try Self.parse(data: data, serverID: server.id, latencyMs: latencyMs)
    }

    public func executePowerAction(_ action: PowerAction, for server: ServerProfile, secret: ServerSecret?) async throws {
        throw ProviderError.unsupportedPowerAction
    }

    public static func parse(data: Data, serverID: UUID, latencyMs: Int? = nil) throws -> ServerMetrics {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ProviderError.parsingFailed("Invalid Netdata JSON")
        }

        func dimValue(_ chart: String, _ dim: String) -> Double? {
            guard let chartObj = root[chart] as? [String: Any],
                  let dims = chartObj["dimensions"] as? [String: Any],
                  let dimObj = dims[dim] as? [String: Any] else { return nil }
            return dimObj["value"] as? Double
        }

        let cpuUser = dimValue("system.cpu", "user") ?? 0
        let cpuSys = dimValue("system.cpu", "system") ?? 0
        let cpuIowait = dimValue("system.cpu", "iowait") ?? 0
        let cpuPct = min(cpuUser + cpuSys + cpuIowait, 100)

        let ramUsedMiB = dimValue("system.ram", "used") ?? 0
        let ramFreeMiB = dimValue("system.ram", "free") ?? 0
        let ramCachedMiB = dimValue("system.ram", "cached") ?? 0
        let ramBuffersMiB = dimValue("system.ram", "buffers") ?? 0
        let ramTotalMiB = ramUsedMiB + ramFreeMiB + ramCachedMiB + ramBuffersMiB

        let diskUsedGiB = dimValue("disk_space._", "used") ?? 0
        let diskAvailGiB = dimValue("disk_space._", "avail") ?? 0
        let diskTotalGiB = diskUsedGiB + diskAvailGiB

        var loadAvg: LoadAverage?
        if let l1 = dimValue("system.load", "load1"),
           let l5 = dimValue("system.load", "load5"),
           let l15 = dimValue("system.load", "load15") {
            loadAvg = LoadAverage(one: l1, five: l5, fifteen: l15)
        }

        let uptime = dimValue("system.uptime", "uptime").map { UInt64(max($0, 0)) }

        return ServerMetrics(
            serverID: serverID,
            timestamp: Date(),
            isOnline: true,
            latencyMs: latencyMs,
            cpuUsagePercent: cpuPct,
            loadAverage: loadAvg,
            ramUsedBytes: UInt64(ramUsedMiB * 1_048_576),
            ramTotalBytes: UInt64(ramTotalMiB * 1_048_576),
            diskUsedBytes: UInt64(diskUsedGiB * 1_073_741_824),
            diskTotalBytes: UInt64(diskTotalGiB * 1_073_741_824),
            uptimeSeconds: uptime
        )
    }
}
