import Foundation
import Network

// MARK: - QR Pairing Payload (`rackpulse://add?...`)

public struct ParsedServerPairing: Equatable, Sendable {
    public let profile: ServerProfile
    public let secret: ServerSecret

    public init(profile: ServerProfile, secret: ServerSecret) {
        self.profile = profile
        self.secret = secret
    }
}

public enum QRPayloadError: Error, LocalizedError, Equatable, Sendable {
    case invalidScheme
    case missingHost
    case unsupportedBackend(String)

    public var errorDescription: String? {
        switch self {
        case .invalidScheme: return "QR code must start with rackpulse://add"
        case .missingHost: return "QR code is missing the server host"
        case .unsupportedBackend(let raw): return "Unsupported server backend: \(raw)"
        }
    }
}

public enum QRPayloadParser {
    public static func parse(_ uriString: String) throws -> ParsedServerPairing {
        let trimmed = uriString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let components = URLComponents(string: trimmed),
              components.scheme?.lowercased() == "rackpulse",
              components.host?.lowercased() == "add" else {
            throw QRPayloadError.invalidScheme
        }

        let items = Dictionary(
            (components.queryItems ?? []).compactMap { item -> (String, String)? in
                guard let value = item.value else { return nil }
                return (item.name.lowercased(), value)
            },
            uniquingKeysWith: { _, latest in latest }
        )

        guard let host = items["host"], !host.isEmpty else {
            throw QRPayloadError.missingHost
        }

        let backendRaw = items["type"] ?? "agent"
        let backend: ServerBackend
        switch backendRaw.lowercased() {
        case "agent", "rackpulseagent": backend = .rackPulseAgent
        case "ssh": backend = .ssh
        case "glances": backend = .glances
        case "beszel": backend = .beszel
        case "netdata": backend = .netdata
        default: throw QRPayloadError.unsupportedBackend(backendRaw)
        }

        let port = items["port"].flatMap(Int.init) ?? backend.defaultPort
        let name = items["name"]?.isEmpty == false ? items["name"]! : host
        let useHTTPS = items["tls"] == "1" || items["https"] == "true"
        let powerPolicy: PowerPolicy
        switch items["power"]?.lowercased() {
        case "readonly", "off": powerPolicy = .readOnly
        case "biometric": powerPolicy = .biometricApp
        default: powerPolicy = .twoStepWidget
        }

        let profile = ServerProfile(
            name: name,
            host: host,
            port: port,
            useHTTPS: useHTTPS,
            backend: backend,
            username: items["user"],
            externalSystemID: items["sysid"],
            powerPolicy: powerPolicy
        )
        let secret = ServerSecret(
            apiToken: items["token"],
            sshPassword: items["password"]
        )
        return ParsedServerPairing(profile: profile, secret: secret)
    }

    public static func exportURI(for profile: ServerProfile, token: String? = nil) -> String {
        var components = URLComponents()
        components.scheme = "rackpulse"
        components.host = "add"
        var query: [URLQueryItem] = [
            URLQueryItem(name: "v", value: "1"),
            URLQueryItem(name: "name", value: profile.name),
            URLQueryItem(name: "host", value: profile.host),
            URLQueryItem(name: "port", value: "\(profile.port)"),
            URLQueryItem(name: "type", value: profile.backend == .rackPulseAgent ? "agent" : profile.backend.rawValue),
            URLQueryItem(name: "power", value: profile.powerPolicy.rawValue)
        ]
        if profile.useHTTPS {
            query.append(URLQueryItem(name: "tls", value: "1"))
        }
        if let user = profile.username, !user.isEmpty {
            query.append(URLQueryItem(name: "user", value: user))
        }
        if let token, !token.isEmpty {
            query.append(URLQueryItem(name: "token", value: token))
        }
        components.queryItems = query
        return components.string ?? ""
    }
}

// MARK: - Discovered Server DTO

public struct DiscoveredServer: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let host: String
    public let port: Int
    public let backend: ServerBackend
    public let source: DiscoverySource

    public enum DiscoverySource: String, Sendable {
        case bonjour = "Local Network"
        case tailscale = "Tailscale"
    }

    public init(id: String, name: String, host: String, port: Int, backend: ServerBackend, source: DiscoverySource) {
        self.id = id
        self.name = name
        self.host = host
        self.port = port
        self.backend = backend
        self.source = source
    }
}

// MARK: - Tailscale API Discovery

public struct TailscaleDiscovery: Sendable {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    private struct DevicesResponse: Decodable {
        let devices: [Device]
        struct Device: Decodable {
            let id: String
            let hostname: String
            let name: String
            let addresses: [String]
            let os: String?
        }
    }

    public func fetchDevices(apiToken: String, tailnet: String = "-") async throws -> [DiscoveredServer] {
        guard !apiToken.isEmpty else {
            throw ProviderError.missingCredentials("Tailscale API token")
        }
        guard let url = URL(string: "https://api.tailscale.com/api/v2/tailnet/\(tailnet)/devices") else {
            throw ProviderError.invalidURL
        }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("Bearer \(apiToken)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw ProviderError.transportError("Invalid Tailscale API response")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw http.statusCode == 401
                ? ProviderError.unauthorized
                : ProviderError.httpError(statusCode: http.statusCode, message: "Tailscale API error")
        }

        let decoded = try JSONDecoder().decode(DevicesResponse.self, from: data)
        return decoded.devices.compactMap { device in
            guard let ipv4 = device.addresses.first(where: { !$0.contains(":") }) ?? device.addresses.first else {
                return nil
            }
            return DiscoveredServer(
                id: "ts-\(device.id)",
                name: device.hostname,
                host: ipv4,
                port: ServerBackend.rackPulseAgent.defaultPort,
                backend: .rackPulseAgent,
                source: .tailscale
            )
        }
    }
}

// MARK: - LAN Bonjour / mDNS Discovery

public final class BonjourDiscovery: @unchecked Sendable {
    private var browsers: [NWBrowser] = []
    private var collected: [String: DiscoveredServer] = [:]
    private let lock = NSLock()
    private let queue = DispatchQueue(label: "dev.rackpulse.bonjour")

    public init() {}

    public func start(onUpdate: @escaping @Sendable ([DiscoveredServer]) -> Void) {
        stop()
        let serviceTypes: [(String, ServerBackend, Int)] = [
            ("_rackpulse._tcp", .rackPulseAgent, 7311),
            ("_ssh._tcp", .ssh, 22)
        ]

        for (type, backend, defaultPort) in serviceTypes {
            let params = NWParameters()
            params.includePeerToPeer = true
            let browser = NWBrowser(for: .bonjour(type: type, domain: nil), using: params)
            browser.browseResultsChangedHandler = { [weak self] results, _ in
                guard let self else { return }
                let snapshot = self.merge(results: results, type: type, backend: backend, defaultPort: defaultPort)
                onUpdate(snapshot)
            }
            browser.start(queue: queue)
            browsers.append(browser)
        }
    }

    private func merge(
        results: Set<NWBrowser.Result>,
        type: String,
        backend: ServerBackend,
        defaultPort: Int
    ) -> [DiscoveredServer] {
        lock.lock()
        defer { lock.unlock() }
        for result in results {
            if case .service(let name, _, let domain, _) = result.endpoint {
                let key = "\(type):\(name)"
                let cleanDomain = domain.hasSuffix(".") ? String(domain.dropLast()) : domain
                let host = "\(name).\(cleanDomain)"
                collected[key] = DiscoveredServer(
                    id: key,
                    name: name,
                    host: host,
                    port: defaultPort,
                    backend: backend,
                    source: .bonjour
                )
            }
        }
        return Array(collected.values).sorted { $0.name < $1.name }
    }

    public func stop() {
        for browser in browsers {
            browser.cancel()
        }
        browsers.removeAll()
        lock.lock()
        collected.removeAll()
        lock.unlock()
    }
}
