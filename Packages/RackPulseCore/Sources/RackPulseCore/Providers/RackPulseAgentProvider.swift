import Foundation

public struct RackPulseAgentProvider: ServerProvider, Sendable {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public struct AgentMetricsDTO: Codable, Sendable {
        public let timestamp: Date?
        public let cpuPercent: Double
        public let cpuTempC: Double?
        public let load1: Double?
        public let load5: Double?
        public let load15: Double?
        public let ramUsedBytes: UInt64
        public let ramTotalBytes: UInt64
        public let diskUsedBytes: UInt64
        public let diskTotalBytes: UInt64
        public let netRxBytesPerSec: UInt64?
        public let netTxBytesPerSec: UInt64?
        public let uptimeSeconds: UInt64?
        public let disks: [DiskVolume]?
        public let system: SystemInfo?

        enum CodingKeys: String, CodingKey {
            case timestamp
            case cpuPercent = "cpu_percent"
            case cpuTempC = "cpu_temp_c"
            case load1 = "load_1"
            case load5 = "load_5"
            case load15 = "load_15"
            case ramUsedBytes = "ram_used_bytes"
            case ramTotalBytes = "ram_total_bytes"
            case diskUsedBytes = "disk_used_bytes"
            case diskTotalBytes = "disk_total_bytes"
            case netRxBytesPerSec = "net_rx_bytes_per_sec"
            case netTxBytesPerSec = "net_tx_bytes_per_sec"
            case uptimeSeconds = "uptime_seconds"
            case disks
            case system
        }
    }

    public struct NetTestResult: Codable, Equatable, Sendable {
        public let serverLatencyMs: Int
        public let internetOnline: Bool
        public let internetLatencyMs: Int
        public let target: String

        public init(serverLatencyMs: Int, internetOnline: Bool, internetLatencyMs: Int, target: String) {
            self.serverLatencyMs = serverLatencyMs
            self.internetOnline = internetOnline
            self.internetLatencyMs = internetLatencyMs
            self.target = target
        }
    }

    private struct NetTestDTO: Codable {
        let internetOK: Bool
        let latencyMs: Int
        let target: String?

        enum CodingKeys: String, CodingKey {
            case internetOK = "internet_ok"
            case latencyMs = "latency_ms"
            case target
        }
    }

    public func testNetwork(for server: ServerProfile, secret: ServerSecret?) async throws -> NetTestResult {
        guard let baseURL = server.baseURL else { throw ProviderError.invalidURL }
        let url = baseURL.appendingPathComponent("v1/nettest")
        var request = URLRequest(url: url, timeoutInterval: 6)
        request.httpMethod = "GET"
        if let token = secret?.apiToken, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        let start = Date()
        let (data, response) = try await session.data(for: request)
        let serverMs = Int(Date().timeIntervalSince(start) * 1000)
        try validateHTTP(response: response, data: data)
        let dto = try JSONDecoder().decode(NetTestDTO.self, from: data)
        return NetTestResult(
            serverLatencyMs: serverMs,
            internetOnline: dto.internetOK,
            internetLatencyMs: dto.latencyMs,
            target: dto.target ?? "1.1.1.1"
        )
    }

    private struct HistoryResponseDTO: Codable {
        let points: [HistoryPoint]
    }

    public func fetchHistory(
        for server: ServerProfile,
        secret: ServerSecret?,
        window: HistoryWindow = .h1,
        maxPoints: Int = 90
    ) async throws -> [HistoryPoint] {
        guard let baseURL = server.baseURL else { throw ProviderError.invalidURL }
        var comps = URLComponents(url: baseURL.appendingPathComponent("v1/history"), resolvingAgainstBaseURL: false)
        comps?.queryItems = [
            URLQueryItem(name: "window", value: window.rawValue),
            URLQueryItem(name: "max", value: "\(maxPoints)")
        ]
        guard let url = comps?.url else { throw ProviderError.invalidURL }

        var request = URLRequest(url: url, timeoutInterval: 8)
        request.httpMethod = "GET"
        if let token = secret?.apiToken, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let (data, response) = try await session.data(for: request)
        try validateHTTP(response: response, data: data)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let dto = try decoder.decode(HistoryResponseDTO.self, from: data)
        return dto.points
    }

    public func fetchMetrics(for server: ServerProfile, secret: ServerSecret?) async throws -> ServerMetrics {
        guard let baseURL = server.baseURL else { throw ProviderError.invalidURL }
        let url = baseURL.appendingPathComponent("v1/metrics")

        var request = URLRequest(url: url, timeoutInterval: 8)
        request.httpMethod = "GET"
        if let token = secret?.apiToken, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let start = Date()
        let (data, response) = try await session.data(for: request)
        let latencyMs = Int(Date().timeIntervalSince(start) * 1000)

        try validateHTTP(response: response, data: data)
        return try Self.parse(data: data, serverID: server.id, latencyMs: latencyMs)
    }

    public func executePowerAction(_ action: PowerAction, for server: ServerProfile, secret: ServerSecret?) async throws {
        guard let baseURL = server.baseURL else { throw ProviderError.invalidURL }
        let url = baseURL.appendingPathComponent("v1/power/\(action.rawValue)")

        var request = URLRequest(url: url, timeoutInterval: 8)
        request.httpMethod = "POST"
        if let token = secret?.apiToken, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let (data, response) = try await session.data(for: request)
        try validateHTTP(response: response, data: data)
    }

    public static func parse(data: Data, serverID: UUID, latencyMs: Int? = nil) throws -> ServerMetrics {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let dto: AgentMetricsDTO
        do {
            dto = try decoder.decode(AgentMetricsDTO.self, from: data)
        } catch {
            throw ProviderError.parsingFailed(error.localizedDescription)
        }

        let load: LoadAverage?
        if let l1 = dto.load1, let l5 = dto.load5, let l15 = dto.load15 {
            load = LoadAverage(one: l1, five: l5, fifteen: l15)
        } else {
            load = nil
        }

        return ServerMetrics(
            serverID: serverID,
            timestamp: dto.timestamp ?? Date(),
            isOnline: true,
            latencyMs: latencyMs,
            cpuUsagePercent: dto.cpuPercent,
            cpuTempCelsius: dto.cpuTempC,
            loadAverage: load,
            ramUsedBytes: dto.ramUsedBytes,
            ramTotalBytes: dto.ramTotalBytes,
            diskUsedBytes: dto.diskUsedBytes,
            diskTotalBytes: dto.diskTotalBytes,
            netRxBytesPerSec: dto.netRxBytesPerSec,
            netTxBytesPerSec: dto.netTxBytesPerSec,
            uptimeSeconds: dto.uptimeSeconds,
            disks: dto.disks,
            systemInfo: dto.system
        )
    }

    private func validateHTTP(response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else {
            throw ProviderError.transportError("Invalid HTTP response")
        }
        switch http.statusCode {
        case 200..<300:
            return
        case 401:
            throw ProviderError.unauthorized
        case 403:
            throw ProviderError.powerDisabled
        default:
            let body = String(data: data, encoding: .utf8) ?? ""
            throw ProviderError.httpError(statusCode: http.statusCode, message: body)
        }
    }
}
