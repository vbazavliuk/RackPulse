import RackPulseCore
import SwiftUI
import WidgetKit

struct RackPulseEntry: TimelineEntry {
    let date: Date
    let mode: WidgetDisplayMode
    let servers: [ServerProfile]
    let selectedServerID: UUID?
    let selectedPresetID: UUID?
    let metricsByID: [UUID: ServerMetrics]
    let historyByID: [UUID: [HistoryPoint]]
    let armState: PowerArmState?
    let pickerState: AppGroupStore.WidgetPickerState
    let settings: AppSettings

    var activePreset: WidgetPreset {
        settings.preset(for: selectedPresetID)
    }

    var primaryServer: ServerProfile? {
        if let confirmed = pickerState.confirmedServerID, let match = servers.first(where: { $0.id == confirmed }) {
            return match
        }
        if let selectedServerID, let match = servers.first(where: { $0.id == selectedServerID }) {
            return match
        }
        if let primaryID = settings.primaryServerID, let match = servers.first(where: { $0.id == primaryID }) {
            return match
        }
        return servers.first
    }

    var primaryMetrics: ServerMetrics? {
        guard let server = primaryServer else { return nil }
        return metricsByID[server.id] ?? ServerMetrics.offline(serverID: server.id, error: "No cached telemetry")
    }

    static var placeholder: RackPulseEntry {
        let srv = ServerProfile(name: "Homelab", host: "100.64.0.10")
        return RackPulseEntry(
            date: Date(),
            mode: .single,
            servers: [srv],
            selectedServerID: srv.id,
            selectedPresetID: nil,
            metricsByID: [srv.id: .sample(serverID: srv.id)],
            historyByID: [:],
            armState: nil,
            pickerState: .init(),
            settings: AppSettings()
        )
    }
}

struct RackPulseTimelineProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> RackPulseEntry {
        .placeholder
    }

    func snapshot(for configuration: RackPulseWidgetConfigurationIntent, in context: Context) async -> RackPulseEntry {
        await buildEntry(for: configuration, liveFetch: false)
    }

    func timeline(for configuration: RackPulseWidgetConfigurationIntent, in context: Context) async -> Timeline<RackPulseEntry> {
        let entry = await buildEntry(for: configuration, liveFetch: true)
        let activeTransition = AppGroupStore().loadPowerTransition()
        let nextRefresh: Date
        if activeTransition != nil {
            nextRefresh = Date().addingTimeInterval(10)
        } else {
            let intervalMinutes = max(entry.settings.refreshIntervalMinutes, 1)
            nextRefresh = Calendar.current.date(byAdding: .minute, value: intervalMinutes, to: Date())
                ?? Date().addingTimeInterval(Double(intervalMinutes) * 60)
        }
        return Timeline(entries: [entry], policy: .after(nextRefresh))
    }

    private func buildEntry(for configuration: RackPulseWidgetConfigurationIntent, liveFetch: Bool) async -> RackPulseEntry {
        let store = AppGroupStore()
        let secrets = KeychainStore()
        let settings = store.loadSettings()
        let servers = store.loadServers()
        var cache = store.loadMetricsCache()
        var historyCache: [UUID: [HistoryPoint]] = [:]
        for srv in servers {
            let h = store.loadHistory(for: srv.id)
            if !h.isEmpty { historyCache[srv.id] = h }
        }
        let pickerState = store.loadWidgetPickerState()
        let selectedID = pickerState.confirmedServerID
            ?? configuration.server.flatMap { UUID(uuidString: $0.id) }
            ?? settings.primaryServerID
            ?? servers.first?.id
        let selectedPresetID = configuration.preset.flatMap { UUID(uuidString: $0.id) }

        if liveFetch && !servers.isEmpty {
            let router = ServerProviderRouter()
            let targets: [ServerProfile]
            if configuration.mode == .multi {
                targets = Array(servers.prefix(6))
            } else if let selectedID, let srv = servers.first(where: { $0.id == selectedID }) {
                targets = [srv]
            } else {
                targets = Array(servers.prefix(1))
            }

            await withTaskGroup(of: (UUID, ServerMetrics, [HistoryPoint]).self) { group in
                for server in targets {
                    let secret = try? secrets.load(for: server.id)
                    let previous = cache[server.id]
                    group.addTask {
                        do {
                            var m = try await router.fetchMetrics(for: server, secret: secret)
                            // Preserve last Ping/Internet test result so timeline refresh never wipes it
                            if m.internetOnline == nil {
                                m.internetOnline = previous?.internetOnline
                                m.internetLatencyMs = previous?.internetLatencyMs
                            }
                            let h = await router.fetchHistory(for: server, secret: secret, window: .h1, maxPoints: 30)
                            return (server.id, m, h)
                        } catch {
                            return (server.id, ServerMetrics.offline(serverID: server.id, error: error.localizedDescription), [])
                        }
                    }
                }
                for await (id, m, h) in group {
                    cache[id] = m
                    try? store.saveMetrics(m)
                    if !h.isEmpty {
                        historyCache[id] = h
                        try? store.saveHistory(h, for: id)
                    }
                    if let transition = store.loadPowerTransition(),
                       transition.serverID == id,
                       let expected = transition.expectedOnline,
                       m.isOnline == expected {
                        try? store.setPowerTransition(nil)
                    }
                }
            }
        }

        return RackPulseEntry(
            date: Date(),
            mode: configuration.mode,
            servers: servers,
            selectedServerID: selectedID,
            selectedPresetID: selectedPresetID,
            metricsByID: cache,
            historyByID: historyCache,
            armState: store.loadArmState(),
            pickerState: pickerState,
            settings: settings
        )
    }
}

struct RackPulseWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: RackPulseEntry

    var body: some View {
        Group {
            if entry.servers.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "server.rack")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                    Text(L10n.t(.addServerInApp, lang: entry.settings.language))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            } else if entry.servers.count > 1 && entry.mode == .single && entry.pickerState.isOpen {
                InWidgetServerPickerView(entry: entry, compact: family == .systemSmall)
            } else if entry.mode == .multi && family != .systemSmall {
                MultiServerListWidgetView(
                    servers: entry.servers,
                    metricsByID: entry.metricsByID,
                    preset: entry.activePreset,
                    lang: entry.settings.language,
                    maxRows: family == .systemMedium ? 3 : 6
                )
            } else {
                SingleServerWidgetView(entry: entry, family: family)
            }
        }
        .containerBackground(for: .widget) {
            ZStack {
                switch entry.activePreset.theme {
                case .oledBlack:
                    Color.black
                case .amberTerminal:
                    LinearGradient(
                        colors: [Color(red: 0.22, green: 0.15, blue: 0.03), Color(red: 0.09, green: 0.06, blue: 0.01)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                case .obsidianEmerald:
                    LinearGradient(
                        colors: [Color(red: 0.05, green: 0.24, blue: 0.18), Color(red: 0.03, green: 0.08, blue: 0.10)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                case .appleNative:
                    Color.clear
                }
                if entry.activePreset.theme != .appleNative {
                    ContainerRelativeShape()
                        .inset(by: 1)
                        .stroke(themeBorderColor, lineWidth: 1.5)
                }
            }
        }
    }

    private var themeBorderColor: Color {
        switch entry.activePreset.theme {
        case .obsidianEmerald: return Color(red: 0.19, green: 0.84, blue: 0.45).opacity(0.45)
        case .oledBlack: return Color.white.opacity(0.24)
        case .amberTerminal: return Color(red: 1.0, green: 0.72, blue: 0.12).opacity(0.55)
        case .appleNative: return .clear
        }
    }
}

struct RackPulseWidget: Widget {
    let kind = "RackPulseWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: RackPulseWidgetConfigurationIntent.self,
            provider: RackPulseTimelineProvider()
        ) { entry in
            RackPulseWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("RackPulse")
        .description("Monitor server CPU, RAM, Disk, Network and safely trigger Reboot or Shutdown.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

@main
struct RackPulseWidgetBundle: WidgetBundle {
    var body: some Widget {
        RackPulseWidget()
    }
}
