import Darwin
import Foundation

public struct AppGroupStore: Sendable {
    public static let defaultGroupID = "group.dev.rackpulse.shared"

    public let baseDirectory: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public static func realHomeDirectory() -> URL {
        #if os(macOS)
        if let pw = getpwuid(getuid()), let home = pw.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: home), isDirectory: true)
        }
        #endif
        return FileManager.default.homeDirectoryForCurrentUser
    }

    public init(groupID: String = AppGroupStore.defaultGroupID) {
        if let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID),
           FileManager.default.isWritableFile(atPath: container.path) {
            self.baseDirectory = container.appendingPathComponent("RackPulse", isDirectory: true)
        } else {
            #if os(macOS)
            self.baseDirectory = Self.realHomeDirectory()
                .appendingPathComponent("Library/Application Support/RackPulse", isDirectory: true)
            #else
            let fallback = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            self.baseDirectory = fallback.appendingPathComponent("RackPulse", isDirectory: true)
            #endif
        }
        self.encoder = JSONEncoder()
        self.encoder.dateEncodingStrategy = .iso8601
        self.decoder = JSONDecoder()
        self.decoder.dateDecodingStrategy = .iso8601
    }

    public init(directory: URL) {
        self.baseDirectory = directory
        self.encoder = JSONEncoder()
        self.encoder.dateEncodingStrategy = .iso8601
        self.decoder = JSONDecoder()
        self.decoder.dateDecodingStrategy = .iso8601
    }

    private var serversURL: URL { baseDirectory.appendingPathComponent("servers.json") }
    private var metricsURL: URL { baseDirectory.appendingPathComponent("metrics_cache.json") }
    private var armStateURL: URL { baseDirectory.appendingPathComponent("power_arm.json") }
    private var settingsURL: URL { baseDirectory.appendingPathComponent("settings.json") }
    private var widgetPickerURL: URL { baseDirectory.appendingPathComponent("widget_picker.json") }
    private var powerTransitionURL: URL { baseDirectory.appendingPathComponent("power_transition.json") }

    private func historyURL(for serverID: UUID) -> URL {
        baseDirectory.appendingPathComponent("history_\(serverID.uuidString).json")
    }

    private func ensureDirectory() throws {
        try FileManager.default.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
    }

    // MARK: - Servers

    public func loadServers() -> [ServerProfile] {
        guard let data = try? Data(contentsOf: serversURL),
              let servers = try? decoder.decode([ServerProfile].self, from: data) else {
            return []
        }
        return servers
    }

    public func saveServers(_ servers: [ServerProfile]) throws {
        try ensureDirectory()
        let data = try encoder.encode(servers)
        try data.write(to: serversURL, options: [.atomic])
    }

    public func upsertServer(_ server: ServerProfile) throws {
        var servers = loadServers()
        if let idx = servers.firstIndex(where: { $0.id == server.id }) {
            servers[idx] = server
        } else {
            servers.append(server)
        }
        try saveServers(servers)
    }

    public func deleteServer(id: UUID) throws {
        var servers = loadServers()
        servers.removeAll { $0.id == id }
        try saveServers(servers)
    }

    // MARK: - Metrics Cache

    public func loadMetricsCache() -> [UUID: ServerMetrics] {
        guard let data = try? Data(contentsOf: metricsURL),
              let raw = try? decoder.decode([String: ServerMetrics].self, from: data) else {
            return [:]
        }
        var result: [UUID: ServerMetrics] = [:]
        for (key, value) in raw {
            if let id = UUID(uuidString: key) {
                result[id] = value
            }
        }
        return result
    }

    public func saveMetrics(_ metrics: ServerMetrics) throws {
        try ensureDirectory()
        var cache = loadMetricsCache()
        cache[metrics.serverID] = metrics
        let raw = Dictionary(uniqueKeysWithValues: cache.map { ($0.key.uuidString, $0.value) })
        let data = try encoder.encode(raw)
        try data.write(to: metricsURL, options: [.atomic])
    }

    // MARK: - Power Arm State (2-Step In-Widget Confirmation)

    public func loadArmState(now: Date = Date()) -> PowerArmState? {
        guard let data = try? Data(contentsOf: armStateURL),
              let state = try? decoder.decode(PowerArmState.self, from: data),
              !state.isExpired(at: now) else {
            return nil
        }
        return state
    }

    public func setArmState(_ state: PowerArmState?) throws {
        try ensureDirectory()
        guard let state else {
            try? FileManager.default.removeItem(at: armStateURL)
            return
        }
        let data = try encoder.encode(state)
        try data.write(to: armStateURL, options: [.atomic])
    }

    // MARK: - App & Widget Settings

    public func loadSettings() -> AppSettings {
        guard let data = try? Data(contentsOf: settingsURL),
              let settings = try? decoder.decode(AppSettings.self, from: data) else {
            return AppSettings()
        }
        return settings
    }

    public func saveSettings(_ settings: AppSettings) throws {
        try ensureDirectory()
        let data = try encoder.encode(settings)
        try data.write(to: settingsURL, options: [.atomic])
    }

    // MARK: - History Cache (for Sparklines & Offline Charts)

    public func loadHistory(for serverID: UUID) -> [HistoryPoint] {
        guard let data = try? Data(contentsOf: historyURL(for: serverID)),
              let points = try? decoder.decode([HistoryPoint].self, from: data) else {
            return []
        }
        return points
    }

    public func saveHistory(_ points: [HistoryPoint], for serverID: UUID) throws {
        try ensureDirectory()
        let trimmed = Array(points.suffix(240))
        let data = try encoder.encode(trimmed)
        try data.write(to: historyURL(for: serverID), options: [.atomic])
    }

    // MARK: - In-Widget Interactive Server Picker State

    public struct WidgetPickerState: Codable, Equatable, Sendable {
        public var isOpen: Bool
        public var pendingServerID: UUID?
        public var confirmedServerID: UUID?

        public init(isOpen: Bool = false, pendingServerID: UUID? = nil, confirmedServerID: UUID? = nil) {
            self.isOpen = isOpen
            self.pendingServerID = pendingServerID
            self.confirmedServerID = confirmedServerID
        }
    }

    public func loadWidgetPickerState() -> WidgetPickerState {
        guard let data = try? Data(contentsOf: widgetPickerURL),
              let state = try? decoder.decode(WidgetPickerState.self, from: data) else {
            return WidgetPickerState()
        }
        return state
    }

    public func saveWidgetPickerState(_ state: WidgetPickerState) throws {
        try ensureDirectory()
        let data = try encoder.encode(state)
        try data.write(to: widgetPickerURL, options: [.atomic])
    }

    // MARK: - Power Transition Polling State (Fast refresh after Wake/Reboot/Shutdown)

    public struct PowerTransitionState: Codable, Equatable, Sendable {
        public var serverID: UUID
        public var expectedOnline: Bool?
        public var expiresAt: Date

        public init(serverID: UUID, expectedOnline: Bool?, expiresAt: Date) {
            self.serverID = serverID
            self.expectedOnline = expectedOnline
            self.expiresAt = expiresAt
        }

        public func isExpired(at now: Date = Date()) -> Bool {
            now >= expiresAt
        }
    }

    public func loadPowerTransition(now: Date = Date()) -> PowerTransitionState? {
        guard let data = try? Data(contentsOf: powerTransitionURL),
              let state = try? decoder.decode(PowerTransitionState.self, from: data),
              !state.isExpired(at: now) else {
            return nil
        }
        return state
    }

    public func setPowerTransition(_ state: PowerTransitionState?) throws {
        try ensureDirectory()
        guard let state else {
            try? FileManager.default.removeItem(at: powerTransitionURL)
            return
        }
        let data = try encoder.encode(state)
        try data.write(to: powerTransitionURL, options: [.atomic])
    }
}
