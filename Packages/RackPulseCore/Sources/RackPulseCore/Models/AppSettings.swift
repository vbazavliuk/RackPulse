import Foundation

public enum WidgetGraphicStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case numbers
    case bars
    case gauges
    case sparklines

    public var id: String { rawValue }

    public func title(lang: AppLanguage) -> String {
        switch self {
        case .numbers: return L10n.t(.styleNumbers, lang: lang)
        case .bars: return L10n.t(.styleBars, lang: lang)
        case .gauges: return L10n.t(.styleGauges, lang: lang)
        case .sparklines: return L10n.t(.styleSparklines, lang: lang)
        }
    }
}

public enum WidgetTheme: String, Codable, CaseIterable, Identifiable, Sendable {
    case obsidianEmerald
    case appleNative
    case oledBlack
    case amberTerminal

    public var id: String { rawValue }

    public func title(lang: AppLanguage) -> String {
        switch self {
        case .obsidianEmerald: return L10n.t(.themeObsidian, lang: lang)
        case .appleNative: return L10n.t(.themeApple, lang: lang)
        case .oledBlack: return L10n.t(.themeOLED, lang: lang)
        case .amberTerminal: return L10n.t(.themeAmber, lang: lang)
        }
    }
}

public enum TemperatureUnit: String, Codable, CaseIterable, Identifiable, Sendable {
    case celsius = "°C"
    case fahrenheit = "°F"
    public var id: String { rawValue }
}

public enum NetworkSpeedUnit: String, Codable, CaseIterable, Identifiable, Sendable {
    case bytesPerSec = "MB/s"
    case bitsPerSec = "Mbps"
    public var id: String { rawValue }
}

public enum MenuBarDisplayMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case iconOnly
    case cpu
    case cpuAndTemp
    case network

    public var id: String { rawValue }

    public func title(lang: AppLanguage) -> String {
        switch self {
        case .iconOnly: return L10n.t(.mbIconOnly, lang: lang)
        case .cpu: return L10n.t(.mbCPU, lang: lang)
        case .cpuAndTemp: return L10n.t(.mbCPUTemp, lang: lang)
        case .network: return L10n.t(.mbNet, lang: lang)
        }
    }
}

public enum WidgetMetricOption: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case cpu
    case ram
    case disk
    case temp
    case network
    case load
    case uptime
    case latency

    public var id: String { rawValue }

    public func title(lang: AppLanguage) -> String {
        switch self {
        case .cpu: return L10n.t(.cpu, lang: lang)
        case .ram: return L10n.t(.ram, lang: lang)
        case .disk: return L10n.t(.disk, lang: lang)
        case .temp: return L10n.t(.temp, lang: lang)
        case .load: return L10n.t(.loadAvg, lang: lang)
        case .network: return L10n.t(.network, lang: lang)
        case .uptime: return L10n.t(.uptime, lang: lang)
        case .latency: return L10n.t(.latency, lang: lang)
        }
    }
}

public enum PingDisplayMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case internet
    case server
    case both

    public var id: String { rawValue }

    public func title(lang: AppLanguage) -> String {
        switch self {
        case .internet: return L10n.t(.pingInternetOnly, lang: lang)
        case .server: return L10n.t(.pingServerOnly, lang: lang)
        case .both: return L10n.t(.pingBoth, lang: lang)
        }
    }
}

public struct AlertThresholds: Codable, Equatable, Hashable, Sendable {
    public var alertsEnabled: Bool
    public var warningPercent: Double
    public var criticalPercent: Double
    public var criticalTempCelsius: Double

    public init(
        alertsEnabled: Bool = false,
        warningPercent: Double = 60,
        criticalPercent: Double = 85,
        criticalTempCelsius: Double = 75
    ) {
        self.alertsEnabled = alertsEnabled
        self.warningPercent = warningPercent
        self.criticalPercent = criticalPercent
        self.criticalTempCelsius = criticalTempCelsius
    }

    public func severity(for percent: Double) -> MetricSeverity {
        if percent >= criticalPercent { return .critical }
        if percent >= warningPercent { return .warning }
        return .normal
    }
}

public struct WidgetPreset: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var graphicStyle: WidgetGraphicStyle
    public var theme: WidgetTheme
    public var visibleMetrics: Set<WidgetMetricOption>
    public var metricOrder: [WidgetMetricOption]
    public var selectedDiskMount: String?
    public var showRefreshButton: Bool
    public var showPingButton: Bool
    public var pingDisplayMode: PingDisplayMode
    public var showRebootButton: Bool
    public var showShutdownButton: Bool
    public var compactCornerButtons: Bool

    public init(
        id: UUID = UUID(),
        name: String = "Default",
        graphicStyle: WidgetGraphicStyle = .bars,
        theme: WidgetTheme = .obsidianEmerald,
        visibleMetrics: Set<WidgetMetricOption> = Set(WidgetMetricOption.allCases),
        metricOrder: [WidgetMetricOption] = WidgetMetricOption.allCases,
        selectedDiskMount: String? = nil,
        showRefreshButton: Bool = true,
        showPingButton: Bool = true,
        pingDisplayMode: PingDisplayMode = .internet,
        showRebootButton: Bool = true,
        showShutdownButton: Bool = true,
        compactCornerButtons: Bool = false
    ) {
        self.id = id
        self.name = name
        self.graphicStyle = graphicStyle
        self.theme = theme
        self.visibleMetrics = visibleMetrics
        self.metricOrder = Self.normalizedOrder(metricOrder)
        self.selectedDiskMount = selectedDiskMount
        self.showRefreshButton = showRefreshButton
        self.showPingButton = showPingButton
        self.pingDisplayMode = pingDisplayMode
        self.showRebootButton = showRebootButton
        self.showShutdownButton = showShutdownButton
        self.compactCornerButtons = compactCornerButtons
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Default"
        graphicStyle = try c.decodeIfPresent(WidgetGraphicStyle.self, forKey: .graphicStyle) ?? .bars
        theme = try c.decodeIfPresent(WidgetTheme.self, forKey: .theme) ?? .obsidianEmerald
        visibleMetrics = try c.decodeIfPresent(Set<WidgetMetricOption>.self, forKey: .visibleMetrics) ?? Set(WidgetMetricOption.allCases)
        let savedOrder = try c.decodeIfPresent([WidgetMetricOption].self, forKey: .metricOrder) ?? WidgetMetricOption.allCases
        metricOrder = Self.normalizedOrder(savedOrder)
        selectedDiskMount = try c.decodeIfPresent(String.self, forKey: .selectedDiskMount)
        showRefreshButton = try c.decodeIfPresent(Bool.self, forKey: .showRefreshButton) ?? true
        showPingButton = try c.decodeIfPresent(Bool.self, forKey: .showPingButton) ?? true
        pingDisplayMode = try c.decodeIfPresent(PingDisplayMode.self, forKey: .pingDisplayMode) ?? .internet
        showRebootButton = try c.decodeIfPresent(Bool.self, forKey: .showRebootButton) ?? true
        showShutdownButton = try c.decodeIfPresent(Bool.self, forKey: .showShutdownButton) ?? true
        compactCornerButtons = try c.decodeIfPresent(Bool.self, forKey: .compactCornerButtons) ?? false
    }

    public static func normalizedOrder(_ order: [WidgetMetricOption]) -> [WidgetMetricOption] {
        var result: [WidgetMetricOption] = []
        for m in order where !result.contains(m) { result.append(m) }
        for m in WidgetMetricOption.allCases where !result.contains(m) { result.append(m) }
        return result
    }

    public func shows(_ metric: WidgetMetricOption) -> Bool {
        visibleMetrics.contains(metric)
    }

    /// Ordered active metrics respecting user's custom `metricOrder`.
    public var orderedMetrics: [WidgetMetricOption] {
        Self.normalizedOrder(metricOrder).filter { visibleMetrics.contains($0) }
    }
}

public struct RackPulseBackup: Codable, Sendable {
    public var version: Int
    public var exportedAt: Date
    public var settings: AppSettings
    public var servers: [ServerProfile]

    public init(version: Int = 1, exportedAt: Date = Date(), settings: AppSettings, servers: [ServerProfile]) {
        self.version = version
        self.exportedAt = exportedAt
        self.settings = settings
        self.servers = servers
    }
}

public enum QuickActionOption: String, Codable, CaseIterable, Identifiable, Sendable {
    case sshTerminal
    case copyHost
    case copyMAC
    case openWebUI
    case restartAgent
    case dockerStatus
    case journalErrors
    case diskCleanup
    case checkUpdates

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .sshTerminal: return "terminal"
        case .copyHost: return "doc.on.doc"
        case .copyMAC: return "network"
        case .openWebUI: return "globe"
        case .restartAgent: return "arrow.triangle.2.circlepath.circle"
        case .dockerStatus: return "shippingbox"
        case .journalErrors: return "exclamationmark.bubble"
        case .diskCleanup: return "trash"
        case .checkUpdates: return "arrow.down.circle"
        }
    }

    public func title(lang: AppLanguage) -> String {
        switch (self, lang) {
        case (.sshTerminal, .ru): return "SSH в терминал"
        case (.sshTerminal, .uk): return "SSH у термінал"
        case (.sshTerminal, .de): return "SSH-Terminal"
        case (.sshTerminal, .en): return "SSH Terminal"

        case (.copyHost, .ru): return "Копировать IP"
        case (.copyHost, .uk): return "Копіювати IP"
        case (.copyHost, .de): return "IP kopieren"
        case (.copyHost, .en): return "Copy IP"

        case (.copyMAC, .ru): return "Копировать MAC"
        case (.copyMAC, .uk): return "Копіювати MAC"
        case (.copyMAC, .de): return "MAC kopieren"
        case (.copyMAC, .en): return "Copy MAC"

        case (.openWebUI, .ru): return "Открыть Web UI"
        case (.openWebUI, .uk): return "Відкрити Web UI"
        case (.openWebUI, .de): return "Web-UI öffnen"
        case (.openWebUI, .en): return "Open Web UI"

        case (.restartAgent, .ru): return "Рестарт агента"
        case (.restartAgent, .uk): return "Рестарт агента"
        case (.restartAgent, .de): return "Agent neustarten"
        case (.restartAgent, .en): return "Restart Agent"

        case (.dockerStatus, .ru): return "Docker статус"
        case (.dockerStatus, .uk): return "Docker статус"
        case (.dockerStatus, .de): return "Docker-Status"
        case (.dockerStatus, .en): return "Docker Status"

        case (.journalErrors, .ru): return "Логи ошибок"
        case (.journalErrors, .uk): return "Логи помилок"
        case (.journalErrors, .de): return "Fehler-Logs"
        case (.journalErrors, .en): return "Error Logs"

        case (.diskCleanup, .ru): return "Очистка кэша"
        case (.diskCleanup, .uk): return "Очищення кешу"
        case (.diskCleanup, .de): return "Cache leeren"
        case (.diskCleanup, .en): return "Disk Cleanup"

        case (.checkUpdates, .ru): return "Обновления APT"
        case (.checkUpdates, .uk): return "Оновлення APT"
        case (.checkUpdates, .de): return "APT-Updates"
        case (.checkUpdates, .en): return "Check Updates"
        }
    }

    public static let defaultEnabled: Set<QuickActionOption> = [
        .sshTerminal, .copyHost, .openWebUI, .dockerStatus, .journalErrors
    ]
}

public struct CustomQuickAction: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var command: String
    public var systemImage: String

    public init(id: UUID = UUID(), name: String, command: String, systemImage: String = "terminal") {
        self.id = id
        self.name = name
        self.command = command
        self.systemImage = systemImage
    }
}

public struct AppSettings: Codable, Equatable, Sendable {
    public static let availableIntervals = [1, 5, 10, 15, 30, 60]

    public var language: AppLanguage
    public var refreshIntervalMinutes: Int
    public var temperatureUnit: TemperatureUnit
    public var networkUnit: NetworkSpeedUnit
    public var menuBarDisplayMode: MenuBarDisplayMode
    public var thresholds: AlertThresholds
    public var showRefreshButton: Bool
    public var showPingButton: Bool
    public var showRebootButton: Bool
    public var showShutdownButton: Bool
    public var compactCornerButtons: Bool
    public var showMenuBarExtra: Bool
    public var primaryServerID: UUID?
    public var selectedDiskMount: String?
    public var graphicStyle: WidgetGraphicStyle
    public var visibleMetrics: Set<WidgetMetricOption>
    public var presets: [WidgetPreset]
    public var activePresetID: UUID?
    public var enabledQuickActions: Set<QuickActionOption>
    public var customQuickActions: [CustomQuickAction]

    public init(
        language: AppLanguage = .ru,
        refreshIntervalMinutes: Int = 5,
        temperatureUnit: TemperatureUnit = .celsius,
        networkUnit: NetworkSpeedUnit = .bytesPerSec,
        menuBarDisplayMode: MenuBarDisplayMode = .iconOnly,
        thresholds: AlertThresholds = AlertThresholds(),
        showRefreshButton: Bool = true,
        showPingButton: Bool = true,
        showRebootButton: Bool = true,
        showShutdownButton: Bool = true,
        compactCornerButtons: Bool = false,
        showMenuBarExtra: Bool = true,
        primaryServerID: UUID? = nil,
        selectedDiskMount: String? = nil,
        graphicStyle: WidgetGraphicStyle = .bars,
        visibleMetrics: Set<WidgetMetricOption> = Set(WidgetMetricOption.allCases),
        presets: [WidgetPreset]? = nil,
        activePresetID: UUID? = nil,
        enabledQuickActions: Set<QuickActionOption> = QuickActionOption.defaultEnabled,
        customQuickActions: [CustomQuickAction] = []
    ) {
        self.language = language
        self.refreshIntervalMinutes = refreshIntervalMinutes
        self.temperatureUnit = temperatureUnit
        self.networkUnit = networkUnit
        self.menuBarDisplayMode = menuBarDisplayMode
        self.thresholds = thresholds
        self.showRefreshButton = showRefreshButton
        self.showPingButton = showPingButton
        self.showRebootButton = showRebootButton
        self.showShutdownButton = showShutdownButton
        self.compactCornerButtons = compactCornerButtons
        self.showMenuBarExtra = showMenuBarExtra
        self.primaryServerID = primaryServerID
        self.selectedDiskMount = selectedDiskMount
        self.graphicStyle = graphicStyle
        self.visibleMetrics = visibleMetrics
        let defaultPreset = WidgetPreset(
            name: "Default",
            graphicStyle: graphicStyle,
            visibleMetrics: visibleMetrics,
            selectedDiskMount: selectedDiskMount,
            showRefreshButton: showRefreshButton,
            showPingButton: showPingButton,
            showRebootButton: showRebootButton,
            showShutdownButton: showShutdownButton,
            compactCornerButtons: compactCornerButtons
        )
        self.presets = (presets?.isEmpty == false) ? presets! : [defaultPreset]
        self.activePresetID = activePresetID ?? self.presets.first?.id
        self.enabledQuickActions = enabledQuickActions
        self.customQuickActions = customQuickActions
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        language = try c.decodeIfPresent(AppLanguage.self, forKey: .language) ?? .ru
        refreshIntervalMinutes = try c.decodeIfPresent(Int.self, forKey: .refreshIntervalMinutes) ?? 5
        temperatureUnit = try c.decodeIfPresent(TemperatureUnit.self, forKey: .temperatureUnit) ?? .celsius
        networkUnit = try c.decodeIfPresent(NetworkSpeedUnit.self, forKey: .networkUnit) ?? .bytesPerSec
        menuBarDisplayMode = try c.decodeIfPresent(MenuBarDisplayMode.self, forKey: .menuBarDisplayMode) ?? .iconOnly
        thresholds = try c.decodeIfPresent(AlertThresholds.self, forKey: .thresholds) ?? AlertThresholds()
        showRefreshButton = try c.decodeIfPresent(Bool.self, forKey: .showRefreshButton) ?? true
        showPingButton = try c.decodeIfPresent(Bool.self, forKey: .showPingButton) ?? true
        showRebootButton = try c.decodeIfPresent(Bool.self, forKey: .showRebootButton) ?? true
        showShutdownButton = try c.decodeIfPresent(Bool.self, forKey: .showShutdownButton) ?? true
        compactCornerButtons = try c.decodeIfPresent(Bool.self, forKey: .compactCornerButtons) ?? false
        showMenuBarExtra = try c.decodeIfPresent(Bool.self, forKey: .showMenuBarExtra) ?? true
        primaryServerID = try c.decodeIfPresent(UUID.self, forKey: .primaryServerID)
        selectedDiskMount = try c.decodeIfPresent(String.self, forKey: .selectedDiskMount)
        graphicStyle = try c.decodeIfPresent(WidgetGraphicStyle.self, forKey: .graphicStyle) ?? .bars
        visibleMetrics = try c.decodeIfPresent(Set<WidgetMetricOption>.self, forKey: .visibleMetrics) ?? Set(WidgetMetricOption.allCases)

        if let saved = try c.decodeIfPresent([WidgetPreset].self, forKey: .presets), !saved.isEmpty {
            presets = saved
        } else {
            presets = [
                WidgetPreset(
                    name: "Default",
                    graphicStyle: graphicStyle,
                    visibleMetrics: visibleMetrics,
                    selectedDiskMount: selectedDiskMount,
                    showRefreshButton: showRefreshButton,
                    showPingButton: showPingButton,
                    showRebootButton: showRebootButton,
                    showShutdownButton: showShutdownButton,
                    compactCornerButtons: compactCornerButtons
                )
            ]
        }
        activePresetID = try c.decodeIfPresent(UUID.self, forKey: .activePresetID) ?? presets.first?.id
        enabledQuickActions = try c.decodeIfPresent(Set<QuickActionOption>.self, forKey: .enabledQuickActions) ?? QuickActionOption.defaultEnabled
        customQuickActions = try c.decodeIfPresent([CustomQuickAction].self, forKey: .customQuickActions) ?? []
    }

    public var defaultPreset: WidgetPreset {
        if let activePresetID, let match = presets.first(where: { $0.id == activePresetID }) {
            return match
        }
        return presets.first ?? WidgetPreset()
    }

    public func preset(for id: UUID?) -> WidgetPreset {
        if let id, let match = presets.first(where: { $0.id == id }) {
            return match
        }
        return defaultPreset
    }

    public func shows(_ metric: WidgetMetricOption) -> Bool {
        defaultPreset.shows(metric)
    }

    public mutating func syncTopLevelFromActivePreset() {
        let p = defaultPreset
        graphicStyle = p.graphicStyle
        visibleMetrics = p.visibleMetrics
        selectedDiskMount = p.selectedDiskMount
        showRefreshButton = p.showRefreshButton
        showPingButton = p.showPingButton
        showRebootButton = p.showRebootButton
        showShutdownButton = p.showShutdownButton
        compactCornerButtons = p.compactCornerButtons
    }
}
