import AppIntents
import Foundation
import RackPulseCore
import WidgetKit

public enum WidgetDisplayMode: String, AppEnum, Sendable {
    case single
    case multi

    public static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Display Mode")
    public static let caseDisplayRepresentations: [WidgetDisplayMode: DisplayRepresentation] = [
        .single: DisplayRepresentation(title: "Single Server"),
        .multi: DisplayRepresentation(title: "Multi-Server Dashboard")
    ]
}

public struct ServerAppEntity: AppEntity, Sendable {
    public let id: String
    public let name: String

    public static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Server")
    public static let defaultQuery = ServerEntityQuery()

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

public struct ServerEntityQuery: EntityQuery {
    public init() {}

    public func entities(for identifiers: [String]) async throws -> [ServerAppEntity] {
        let servers = AppGroupStore().loadServers()
        return servers
            .filter { identifiers.contains($0.id.uuidString) }
            .map { ServerAppEntity(id: $0.id.uuidString, name: $0.name) }
    }

    public func suggestedEntities() async throws -> [ServerAppEntity] {
        AppGroupStore().loadServers().map { ServerAppEntity(id: $0.id.uuidString, name: $0.name) }
    }

    public func defaultResult() async -> ServerAppEntity? {
        AppGroupStore().loadServers().first.map { ServerAppEntity(id: $0.id.uuidString, name: $0.name) }
    }
}

public struct PresetAppEntity: AppEntity, Sendable {
    public let id: String
    public let name: String

    public static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Widget Preset")
    public static let defaultQuery = PresetEntityQuery()

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

public struct PresetEntityQuery: EntityQuery {
    public init() {}

    public func entities(for identifiers: [String]) async throws -> [PresetAppEntity] {
        AppGroupStore().loadSettings().presets
            .filter { identifiers.contains($0.id.uuidString) }
            .map { PresetAppEntity(id: $0.id.uuidString, name: $0.name) }
    }

    public func suggestedEntities() async throws -> [PresetAppEntity] {
        AppGroupStore().loadSettings().presets.map { PresetAppEntity(id: $0.id.uuidString, name: $0.name) }
    }

    public func defaultResult() async -> PresetAppEntity? {
        let p = AppGroupStore().loadSettings().defaultPreset
        return PresetAppEntity(id: p.id.uuidString, name: p.name)
    }
}

public struct RackPulseWidgetConfigurationIntent: WidgetConfigurationIntent {
    public static let title: LocalizedStringResource = "Configure RackPulse Widget"
    public static let description = IntentDescription("Choose single-server telemetry or multi-server overview, server, and visual preset.")

    @Parameter(title: "Mode", default: .single)
    public var mode: WidgetDisplayMode

    @Parameter(title: "Server (Single Mode)")
    public var server: ServerAppEntity?

    @Parameter(title: "Widget Preset")
    public var preset: PresetAppEntity?

    public init() {}
}

// MARK: - Interactive Widget Intents

public struct RefreshMetricsIntent: AppIntent {
    public static let title: LocalizedStringResource = "Refresh Server Metrics"

    @Parameter(title: "Server ID")
    public var serverID: String?

    public init() {}
    public init(serverID: String?) {
        self.serverID = serverID
    }

    public func perform() async throws -> some IntentResult {
        let store = AppGroupStore()
        let secrets = KeychainStore()
        let router = ServerProviderRouter()
        let servers = store.loadServers()

        let targets: [ServerProfile]
        if let serverID, let uuid = UUID(uuidString: serverID) {
            targets = servers.filter { $0.id == uuid }
        } else {
            targets = servers
        }

        for server in targets {
            let secret = try? secrets.load(for: server.id)
            do {
                let metrics = try await router.fetchMetrics(for: server, secret: secret)
                try? store.saveMetrics(metrics)
            } catch {
                try? store.saveMetrics(.offline(serverID: server.id, error: error.localizedDescription))
            }
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

public struct PingTestIntent: AppIntent {
    public static let title: LocalizedStringResource = "Ping & Internet Test"

    @Parameter(title: "Server ID")
    public var serverID: String

    public init() { self.serverID = "" }
    public init(serverID: UUID) { self.serverID = serverID.uuidString }

    public func perform() async throws -> some IntentResult {
        let store = AppGroupStore()
        let secrets = KeychainStore()
        let router = ServerProviderRouter()

        guard let uuid = UUID(uuidString: serverID),
              let server = store.loadServers().first(where: { $0.id == uuid }) else {
            return .result()
        }

        let secret = try? secrets.load(for: server.id)
        var current = store.loadMetricsCache()[server.id] ?? ServerMetrics(serverID: server.id, isOnline: true)
        do {
            let res = try await router.testNetwork(for: server, secret: secret)
            current.isOnline = true
            current.latencyMs = res.serverLatencyMs
            current.internetOnline = res.internetOnline
            current.internetLatencyMs = res.internetLatencyMs
            current.timestamp = Date()
            try? store.saveMetrics(current)
        } catch {
            current.isOnline = false
            current.internetOnline = false
            current.errorMessage = error.localizedDescription
            try? store.saveMetrics(current)
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

public struct PowerActionIntent: AppIntent {
    public static let title: LocalizedStringResource = "Server Power Action"

    @Parameter(title: "Server ID")
    public var serverID: String

    @Parameter(title: "Action")
    public var actionRaw: String

    public init() {
        self.serverID = ""
        self.actionRaw = PowerAction.reboot.rawValue
    }

    public init(serverID: UUID, action: PowerAction) {
        self.serverID = serverID.uuidString
        self.actionRaw = action.rawValue
    }

    public func perform() async throws -> some IntentResult {
        let store = AppGroupStore()
        let guardEngine = PowerGuard(store: store)

        guard let uuid = UUID(uuidString: serverID),
              let action = PowerAction(rawValue: actionRaw),
              let server = store.loadServers().first(where: { $0.id == uuid }) else {
            return .result()
        }

        let decision = try guardEngine.handleWidgetTap(server: server, action: action)
        switch decision {
        case .blockedReadOnly, .armed, .requiresBiometricApp:
            break
        case .confirmedExecute:
            let secret = try? KeychainStore().load(for: server.id)
            try? await ServerProviderRouter().executePowerAction(action, for: server, secret: secret)
            let expectedOnline: Bool? = action == .shutdown ? false : nil
            let duration: TimeInterval = action == .reboot ? 120 : 90
            try? store.setPowerTransition(
                AppGroupStore.PowerTransitionState(
                    serverID: server.id,
                    expectedOnline: expectedOnline,
                    expiresAt: Date().addingTimeInterval(duration)
                )
            )
        }

        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

public struct CancelPowerArmIntent: AppIntent {
    public static let title: LocalizedStringResource = "Cancel Armed Power Action"

    public init() {}

    public func perform() async throws -> some IntentResult {
        try? PowerGuard(store: AppGroupStore()).cancelArm()
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

public struct WakeServerIntent: AppIntent {
    public static let title: LocalizedStringResource = "Wake Server (Wake-on-LAN)"

    @Parameter(title: "Server ID")
    public var serverID: String

    public init() { self.serverID = "" }
    public init(serverID: UUID) { self.serverID = serverID.uuidString }

    public func perform() async throws -> some IntentResult {
        let store = AppGroupStore()
        if let uuid = UUID(uuidString: serverID),
           let server = store.loadServers().first(where: { $0.id == uuid }),
           let mac = server.macAddress, !mac.isEmpty {
            try? WakeOnLAN.wake(macAddress: mac)
            try? store.setPowerTransition(
                AppGroupStore.PowerTransitionState(
                    serverID: server.id,
                    expectedOnline: true,
                    expiresAt: Date().addingTimeInterval(90)
                )
            )
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

// MARK: - In-Widget Server Picker Intents

public struct ToggleServerPickerIntent: AppIntent {
    public static let title: LocalizedStringResource = "Toggle Server Picker"

    @Parameter(title: "Open")
    public var open: Bool

    public init() { self.open = true }
    public init(open: Bool) { self.open = open }

    public func perform() async throws -> some IntentResult {
        let store = AppGroupStore()
        var state = store.loadWidgetPickerState()
        state.isOpen = open
        if open && state.pendingServerID == nil {
            state.pendingServerID = state.confirmedServerID ?? store.loadServers().first?.id
        }
        try? store.saveWidgetPickerState(state)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

public struct StageServerSelectionIntent: AppIntent {
    public static let title: LocalizedStringResource = "Highlight Server in Picker"

    @Parameter(title: "Server ID")
    public var serverID: String

    public init() { self.serverID = "" }
    public init(serverID: UUID) { self.serverID = serverID.uuidString }

    public func perform() async throws -> some IntentResult {
        let store = AppGroupStore()
        var state = store.loadWidgetPickerState()
        state.isOpen = true
        state.pendingServerID = UUID(uuidString: serverID)
        try? store.saveWidgetPickerState(state)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

public struct ConfirmServerSelectionIntent: AppIntent {
    public static let title: LocalizedStringResource = "Confirm Selected Server"

    public init() {}

    public func perform() async throws -> some IntentResult {
        let store = AppGroupStore()
        var state = store.loadWidgetPickerState()
        if let pending = state.pendingServerID {
            state.confirmedServerID = pending
        }
        state.isOpen = false
        try? store.saveWidgetPickerState(state)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
