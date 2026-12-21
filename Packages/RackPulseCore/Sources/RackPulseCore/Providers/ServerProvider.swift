import Foundation

public enum ProviderError: Error, LocalizedError, Equatable, Sendable {
    case invalidURL
    case unauthorized
    case powerDisabled
    case unsupportedPowerAction
    case missingCredentials(String)
    case httpError(statusCode: Int, message: String)
    case parsingFailed(String)
    case transportError(String)

    public var errorDescription: String? {
        switch self {
        case .invalidURL: return "Invalid server host or port."
        case .unauthorized: return "Authentication failed. Check your API token or SSH credentials."
        case .powerDisabled: return "Power actions are disabled on this server (start agent with --allow-power)."
        case .unsupportedPowerAction: return "This backend is read-only. Configure SSH fallback to enable power actions."
        case .missingCredentials(let detail): return "Missing credentials: \(detail)"
        case .httpError(let code, let message): return "HTTP \(code): \(message)"
        case .parsingFailed(let detail): return "Failed to parse server telemetry: \(detail)"
        case .transportError(let detail): return detail
        }
    }
}

public protocol ServerProvider: Sendable {
    func fetchMetrics(for server: ServerProfile, secret: ServerSecret?) async throws -> ServerMetrics
    func executePowerAction(_ action: PowerAction, for server: ServerProfile, secret: ServerSecret?) async throws
}

public enum PowerGuardResult: Equatable, Sendable {
    case blockedReadOnly
    case requiresBiometricApp(deepLink: URL)
    case armed(PowerArmState)
    case confirmedExecute
}

public struct PowerGuard: Sendable {
    private let store: AppGroupStore

    public init(store: AppGroupStore) {
        self.store = store
    }

    /// Evaluates a widget tap on Reboot/Shutdown according to the server's PowerPolicy.
    public func handleWidgetTap(
        server: ServerProfile,
        action: PowerAction,
        now: Date = Date()
    ) throws -> PowerGuardResult {
        switch server.powerPolicy {
        case .readOnly:
            return .blockedReadOnly
        case .biometricApp:
            let url = URL(string: "rackpulse://power-confirm/\(server.id.uuidString)/\(action.rawValue)")!
            return .requiresBiometricApp(deepLink: url)
        case .twoStepWidget:
            if let existing = store.loadArmState(now: now),
               existing.matches(serverID: server.id, action: action, at: now) {
                try store.setArmState(nil)
                return .confirmedExecute
            }
            let armed = PowerArmState(serverID: server.id, action: action, armedAt: now)
            try store.setArmState(armed)
            return .armed(armed)
        }
    }

    public func cancelArm() throws {
        try store.setArmState(nil)
    }
}

public struct ServerProviderRouter: ServerProvider, Sendable {
    private let agentProvider: RackPulseAgentProvider
    private let sshProvider: SSHProvider
    private let glancesProvider: GlancesProvider
    private let beszelProvider: BeszelProvider
    private let netdataProvider: NetdataProvider

    public init(
        session: URLSession = .shared,
        sshTransport: (any SSHTransport)? = nil
    ) {
        self.agentProvider = RackPulseAgentProvider(session: session)
        self.sshProvider = SSHProvider(transport: sshTransport ?? DefaultSSHTransport.make())
        self.glancesProvider = GlancesProvider(session: session)
        self.beszelProvider = BeszelProvider(session: session)
        self.netdataProvider = NetdataProvider(session: session)
    }

    public func fetchMetrics(for server: ServerProfile, secret: ServerSecret?) async throws -> ServerMetrics {
        switch server.backend {
        case .rackPulseAgent:
            return try await agentProvider.fetchMetrics(for: server, secret: secret)
        case .ssh:
            return try await sshProvider.fetchMetrics(for: server, secret: secret)
        case .glances:
            return try await glancesProvider.fetchMetrics(for: server, secret: secret)
        case .beszel:
            return try await beszelProvider.fetchMetrics(for: server, secret: secret)
        case .netdata:
            return try await netdataProvider.fetchMetrics(for: server, secret: secret)
        }
    }

    public func fetchHistory(
        for server: ServerProfile,
        secret: ServerSecret?,
        window: HistoryWindow = .h1,
        maxPoints: Int = 90
    ) async -> [HistoryPoint] {
        guard server.backend == .rackPulseAgent else { return [] }
        return (try? await agentProvider.fetchHistory(for: server, secret: secret, window: window, maxPoints: maxPoints)) ?? []
    }

    public func testNetwork(for server: ServerProfile, secret: ServerSecret?) async throws -> RackPulseAgentProvider.NetTestResult {
        if server.backend == .rackPulseAgent {
            return try await agentProvider.testNetwork(for: server, secret: secret)
        }
        let start = Date()
        _ = try await fetchMetrics(for: server, secret: secret)
        let ms = Int(Date().timeIntervalSince(start) * 1000)
        return RackPulseAgentProvider.NetTestResult(serverLatencyMs: ms, internetOnline: true, internetLatencyMs: ms, target: server.host)
    }

    public func executePowerAction(_ action: PowerAction, for server: ServerProfile, secret: ServerSecret?) async throws {
        guard server.powerPolicy != .readOnly else {
            throw ProviderError.powerDisabled
        }

        switch server.backend {
        case .rackPulseAgent:
            try await agentProvider.executePowerAction(action, for: server, secret: secret)
        case .ssh:
            try await sshProvider.executePowerAction(action, for: server, secret: secret)
        case .glances, .beszel, .netdata:
            guard let fallback = server.sshFallback else {
                throw ProviderError.unsupportedPowerAction
            }
            var sshProfile = server
            sshProfile.backend = .ssh
            sshProfile.port = fallback.port
            sshProfile.username = fallback.username
            try await sshProvider.executePowerAction(action, for: sshProfile, secret: secret)
        }
    }
}
