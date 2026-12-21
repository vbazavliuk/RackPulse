import Observation
import RackPulseCore
import SwiftUI
import UserNotifications
import WidgetKit

@MainActor
@Observable
final class ServerViewModel {
    var servers: [ServerProfile] = []
    var metricsByID: [UUID: ServerMetrics] = [:]
    var historyByID: [UUID: [HistoryPoint]] = [:]
    var settings: AppSettings = AppSettings()
    var selectedServerID: UUID?
    var showSettingsSheet = false
    var isRefreshing = false
    var statusBanner: String?
    var pendingPowerConfirm: (server: ServerProfile, action: PowerAction)?
    var pendingQRPairing: ParsedServerPairing?

    let store: AppGroupStore
    let secrets: KeychainStore
    let router: ServerProviderRouter
    private var backgroundPollTask: Task<Void, Never>?
    private var transitionPollTask: Task<Void, Never>?

    init(
        store: AppGroupStore = AppGroupStore(),
        secrets: KeychainStore = KeychainStore(),
        router: ServerProviderRouter = ServerProviderRouter()
    ) {
        self.store = store
        self.secrets = secrets
        self.router = router
        reloadFromDisk()
    }

    var lang: AppLanguage { settings.language }

    var activeServer: ServerProfile? {
        if let selectedServerID, let match = servers.first(where: { $0.id == selectedServerID }) {
            return match
        }
        if let primaryID = settings.primaryServerID, let primary = servers.first(where: { $0.id == primaryID }) {
            return primary
        }
        return servers.first
    }

    func reloadFromDisk() {
        servers = store.loadServers()
        metricsByID = store.loadMetricsCache()
        settings = store.loadSettings()
        if selectedServerID == nil || !servers.contains(where: { $0.id == selectedServerID }) {
            if let primary = settings.primaryServerID, servers.contains(where: { $0.id == primary }) {
                selectedServerID = primary
            } else {
                selectedServerID = servers.first?.id
            }
        }
        for server in servers {
            let cached = store.loadHistory(for: server.id)
            if !cached.isEmpty {
                historyByID[server.id] = cached
            }
        }
    }

    func setPrimaryServer(_ server: ServerProfile) {
        var updated = settings
        updated.primaryServerID = server.id
        saveSettings(updated)
    }

    func saveSettings(_ updated: AppSettings) {
        settings = updated
        do {
            try store.saveSettings(updated)
            WidgetCenter.shared.reloadAllTimelines()
            #if os(macOS)
            NotificationCenter.default.post(name: .rackPulseSettingsDidChange, object: nil)
            #endif
        } catch {
            statusBanner = error.localizedDescription
        }
    }

    @discardableResult
    func saveServer(_ profile: ServerProfile, secret: ServerSecret?) throws -> Bool {
        try store.upsertServer(profile)
        if let secret {
            try secrets.save(secret, for: profile.id)
        }
        selectedServerID = profile.id
        reloadFromDisk()
        WidgetCenter.shared.reloadAllTimelines()
        return true
    }

    func deleteServer(_ profile: ServerProfile) {
        do {
            try store.deleteServer(id: profile.id)
            try? secrets.delete(for: profile.id)
            reloadFromDisk()
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            statusBanner = error.localizedDescription
        }
    }

    func refreshAll() async {
        guard !servers.isEmpty else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        await withTaskGroup(of: (UUID, ServerMetrics, [HistoryPoint]).self) { group in
            for server in servers {
                let secret = try? secrets.load(for: server.id)
                let router = self.router
                let previous = self.metricsByID[server.id]
                group.addTask {
                    do {
                        var m = try await router.fetchMetrics(for: server, secret: secret)
                        if m.internetOnline == nil {
                            m.internetOnline = previous?.internetOnline
                            m.internetLatencyMs = previous?.internetLatencyMs
                        }
                        let hist = await router.fetchHistory(for: server, secret: secret, window: .h1, maxPoints: 90)
                        return (server.id, m, hist)
                    } catch {
                        return (server.id, ServerMetrics.offline(serverID: server.id, error: error.localizedDescription), [])
                    }
                }
            }
            for await (id, metrics, hist) in group {
                metricsByID[id] = metrics
                try? store.saveMetrics(metrics)
                if !hist.isEmpty {
                    historyByID[id] = hist
                    try? store.saveHistory(hist, for: id)
                }
            }
        }
        WidgetCenter.shared.reloadAllTimelines()
        #if os(macOS)
        NotificationCenter.default.post(name: .rackPulseMetricsDidChange, object: nil)
        #endif
        evaluateAlerts()
    }

    private var lastAlertDates: [String: Date] = [:]

    private func evaluateAlerts() {
        let cfg = settings.thresholds
        guard cfg.alertsEnabled else { return }
        let now = Date()
        let cooldown: TimeInterval = 15 * 60

        for server in servers {
            guard let m = metricsByID[server.id] else { continue }
            var alertTitle: String?
            var alertBody: String?
            var keySuffix = ""

            if !m.isOnline {
                keySuffix = "offline"
                alertTitle = "\(server.name) Offline"
                alertBody = m.errorMessage ?? "Server is unreachable."
            } else if let temp = m.cpuTempCelsius, temp >= cfg.criticalTempCelsius {
                keySuffix = "temp"
                alertTitle = "\(server.name): High CPU Temp"
                alertBody = "CPU temperature reached \(MetricsFormatter.formatTemp(temp, fahrenheit: settings.temperatureUnit == .fahrenheit))."
            } else if m.totalDiskUsagePercent >= cfg.criticalPercent {
                keySuffix = "disk"
                alertTitle = "\(server.name): Disk Critical"
                alertBody = "Disk usage is at \(Int(m.totalDiskUsagePercent.rounded()))%."
            }

            if let title = alertTitle, let body = alertBody {
                let key = "\(server.id.uuidString):\(keySuffix)"
                if let last = lastAlertDates[key], now.timeIntervalSince(last) < cooldown {
                    continue
                }
                lastAlertDates[key] = now
                let content = UNMutableNotificationContent()
                content.title = title
                content.body = body
                content.sound = .default
                let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
                UNUserNotificationCenter.current().add(req)
            }
        }
    }

    func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func startBackgroundPolling() {
        guard backgroundPollTask == nil else { return }
        backgroundPollTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { break }
                let intervalSeconds = UInt64(max(self.settings.refreshIntervalMinutes, 1)) * 60
                try? await Task.sleep(nanoseconds: intervalSeconds * 1_000_000_000)
                guard !Task.isCancelled else { break }
                if !self.isRefreshing {
                    await self.refreshAll()
                }
            }
        }
    }

    @discardableResult
    func refreshServer(_ server: ServerProfile) async -> ServerMetrics {
        let secret = try? secrets.load(for: server.id)
        let previous = metricsByID[server.id]
        let metrics: ServerMetrics
        let hist: [HistoryPoint]
        do {
            var m = try await router.fetchMetrics(for: server, secret: secret)
            if m.internetOnline == nil {
                m.internetOnline = previous?.internetOnline
                m.internetLatencyMs = previous?.internetLatencyMs
            }
            hist = await router.fetchHistory(for: server, secret: secret, window: .h1, maxPoints: 90)
            metrics = m
        } catch {
            metrics = ServerMetrics.offline(serverID: server.id, error: error.localizedDescription)
            hist = []
        }
        metricsByID[server.id] = metrics
        try? store.saveMetrics(metrics)
        if !hist.isEmpty {
            historyByID[server.id] = hist
            try? store.saveHistory(hist, for: server.id)
        }
        WidgetCenter.shared.reloadAllTimelines()
        #if os(macOS)
        NotificationCenter.default.post(name: .rackPulseMetricsDidChange, object: nil)
        #endif
        evaluateAlerts()
        return metrics
    }

    func watchPowerTransition(for server: ServerProfile, expectedOnline: Bool?, durationSeconds: TimeInterval = 90) {
        let deadline = Date().addingTimeInterval(durationSeconds)
        try? store.setPowerTransition(
            AppGroupStore.PowerTransitionState(
                serverID: server.id,
                expectedOnline: expectedOnline,
                expiresAt: deadline
            )
        )
        WidgetCenter.shared.reloadAllTimelines()

        transitionPollTask?.cancel()
        transitionPollTask = Task { [weak self] in
            while !Task.isCancelled && Date() < deadline {
                try? await Task.sleep(nanoseconds: 5 * 1_000_000_000)
                guard !Task.isCancelled, let self else { break }
                let m = await self.refreshServer(server)
                if let expectedOnline, m.isOnline == expectedOnline {
                    try? self.store.setPowerTransition(nil)
                    break
                }
            }
            guard let self else { return }
            if let current = self.store.loadPowerTransition(), current.serverID == server.id {
                try? self.store.setPowerTransition(nil)
            }
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    func wakeServer(_ server: ServerProfile) {
        guard let mac = server.macAddress, !mac.isEmpty else {
            statusBanner = "Set a MAC address first to use Wake-on-LAN."
            return
        }
        do {
            try WakeOnLAN.wake(macAddress: mac)
            statusBanner = "Wake-on-LAN packet sent to \(server.name) (\(mac))."
            watchPowerTransition(for: server, expectedOnline: true, durationSeconds: 90)
        } catch {
            statusBanner = error.localizedDescription
        }
    }

    func exportBackupData() throws -> Data {
        let backup = RackPulseBackup(settings: settings, servers: servers)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        return try enc.encode(backup)
    }

    func importBackupData(_ data: Data) throws {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        let backup = try dec.decode(RackPulseBackup.self, from: data)
        try store.saveSettings(backup.settings)
        for srv in backup.servers {
            try store.upsertServer(srv)
        }
        reloadFromDisk()
        WidgetCenter.shared.reloadAllTimelines()
        #if os(macOS)
        NotificationCenter.default.post(name: .rackPulseSettingsDidChange, object: nil)
        #endif
    }

    func loadHistory(for server: ServerProfile, window: HistoryWindow) async {
        let secret = try? secrets.load(for: server.id)
        let hist = await router.fetchHistory(for: server, secret: secret, window: window, maxPoints: 120)
        if !hist.isEmpty {
            historyByID[server.id] = hist
            try? store.saveHistory(hist, for: server.id)
        }
    }

    func runPingTest(on server: ServerProfile) async {
        do {
            let secret = try? secrets.load(for: server.id)
            let res = try await router.testNetwork(for: server, secret: secret)
            var current = metricsByID[server.id] ?? ServerMetrics(serverID: server.id, isOnline: true)
            current.isOnline = true
            current.latencyMs = res.serverLatencyMs
            current.internetOnline = res.internetOnline
            current.internetLatencyMs = res.internetLatencyMs
            metricsByID[server.id] = current
            try? store.saveMetrics(current)
            WidgetCenter.shared.reloadAllTimelines()
            let netStatus = res.internetOnline
                ? "\(L10n.t(.netOK, lang: lang)) (\(res.internetLatencyMs) ms)"
                : L10n.t(.netDown, lang: lang)
            statusBanner = "\(server.name): \(res.serverLatencyMs) ms · \(netStatus)"
        } catch {
            statusBanner = error.localizedDescription
        }
    }

    func executePower(_ action: PowerAction, on server: ServerProfile) async {
        do {
            let secret = try? secrets.load(for: server.id)
            try await router.executePowerAction(action, for: server, secret: secret)
            statusBanner = "\(action.title) command sent to \(server.name)."
            let expectedOnline: Bool? = action == .shutdown ? false : nil
            let duration: TimeInterval = action == .reboot ? 120 : 90
            watchPowerTransition(for: server, expectedOnline: expectedOnline, durationSeconds: duration)
        } catch {
            statusBanner = error.localizedDescription
        }
    }

    #if os(macOS)
    func copyToClipboard(_ value: String, label: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        statusBanner = "\(label): \(value)"
    }

    func openWebUI(for server: ServerProfile) {
        let raw = (server.webURL ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else {
            statusBanner = lang == .ru
                ? "Укажи Web UI URL в карточке подключения (например, http://\(server.host):9000)."
                : lang == .uk
                    ? "Вкажи Web UI URL у картці підключення (наприклад, http://\(server.host):9000)."
                    : "Set a Web UI URL in the Connection card first (e.g. http://\(server.host):9000)."
            return
        }
        let normalized = raw.contains("://") ? raw : "http://\(raw)"
        guard let url = URL(string: normalized) else {
            statusBanner = "Invalid Web UI URL: \(raw)"
            return
        }
        NSWorkspace.shared.open(url)
    }

    func openSSHTerminal(for server: ServerProfile, command: String? = nil) {
        let user = (server.sshFallback?.username ?? server.username)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let userPrefix = (user?.isEmpty == false) ? "\(user!)@" : ""
        let sshPort = server.sshFallback?.port

        // Plain interactive SSH: use native ssh:// URL (instant, no AppleEvents or Gatekeeper)
        if command == nil || command?.isEmpty == true {
            var components = URLComponents()
            components.scheme = "ssh"
            components.host = server.host
            if let user, !user.isEmpty { components.user = user }
            if let sshPort, sshPort != 22 { components.port = sshPort }
            if let url = components.url {
                NSWorkspace.shared.open(url)
                return
            }
        }

        let portFlag = (sshPort != nil && sshPort != 22) ? " -p \(sshPort!)" : ""
        let remotePart: String
        if let command, !command.isEmpty {
            let escapedRemote = command.replacingOccurrences(of: "'", with: "'\\''")
            remotePart = " -t '\(escapedRemote)'"
        } else {
            remotePart = ""
        }
        let sshCmd = "ssh\(portFlag) \(userPrefix)\(server.host)\(remotePart)"
        let appleScriptEscaped = sshCmd
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let source = "tell application \"Terminal\" to do script \"\(appleScriptEscaped)\"\ntell application \"Terminal\" to activate"
        if let script = NSAppleScript(source: source) {
            var error: NSDictionary?
            script.executeAndReturnError(&error)
            if let err = error?[NSAppleScript.errorMessage] as? String {
                copyToClipboard(sshCmd, label: "SSH (\(err))")
            }
        }
    }
    #endif

    func handleDeepLink(_ url: URL) {
        guard url.scheme?.lowercased() == "rackpulse" else { return }
        let host = url.host?.lowercased() ?? ""

        if host == "add" {
            if let parsed = try? QRPayloadParser.parse(url.absoluteString) {
                pendingQRPairing = parsed
            }
        } else if host == "server" {
            let parts = url.pathComponents.filter { $0 != "/" }
            if let first = parts.first, let id = UUID(uuidString: first),
               servers.contains(where: { $0.id == id }) {
                selectedServerID = id
            }
        } else if host == "power-confirm" {
            let parts = url.pathComponents.filter { $0 != "/" }
            if parts.count >= 2,
               let id = UUID(uuidString: parts[0]),
               let action = PowerAction(rawValue: parts[1]),
               let server = servers.first(where: { $0.id == id }) {
                pendingPowerConfirm = (server, action)
            }
        }
    }
}

#if os(macOS)
import AppKit
import ServiceManagement

enum LaunchAtLoginManager {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static func setEnabled(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            // Ignored if system login items permission is pending
        }
    }
}

extension Notification.Name {
    static let rackPulseSettingsDidChange = Notification.Name("dev.rackpulse.settingsDidChange")
    static let rackPulseMetricsDidChange = Notification.Name("dev.rackpulse.metricsDidChange")
}

@MainActor
final class StatusBarController: NSObject {
    private var statusItem: NSStatusItem?
    private let popover = NSPopover()
    private let viewModel: ServerViewModel
    private let openMainWindow: () -> Void
    private let openSettings: () -> Void

    init(
        viewModel: ServerViewModel,
        openMainWindow: @escaping () -> Void,
        openSettings: @escaping () -> Void
    ) {
        self.viewModel = viewModel
        self.openMainWindow = openMainWindow
        self.openSettings = openSettings
        super.init()

        popover.behavior = .transient
        popover.animates = true
        popover.contentViewController = NSHostingController(
            rootView: MenuBarContentView(
                viewModel: viewModel,
                openMainWindow: { [weak self] in
                    self?.popover.performClose(nil)
                    openMainWindow()
                },
                openSettings: { [weak self] in
                    self?.popover.performClose(nil)
                    openSettings()
                }
            )
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(syncVisibility),
            name: .rackPulseSettingsDidChange,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(updateTitle),
            name: .rackPulseMetricsDidChange,
            object: nil
        )
        syncVisibility()
    }

    @objc func syncVisibility() {
        if viewModel.settings.showMenuBarExtra {
            if statusItem == nil {
                let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
                if let button = item.button {
                    button.image = NSImage(systemSymbolName: "server.rack", accessibilityDescription: "RackPulse")
                    button.imagePosition = .imageLeading
                    button.target = self
                    button.action = #selector(handleStatusBarClick(_:))
                    button.sendAction(on: [.leftMouseUp, .rightMouseUp])
                }
                statusItem = item
            }
            updateTitle()
        } else {
            popover.performClose(nil)
            if let item = statusItem {
                NSStatusBar.system.removeStatusItem(item)
                statusItem = nil
            }
        }
    }

    @objc func updateTitle() {
        guard let button = statusItem?.button else { return }
        let mode = viewModel.settings.menuBarDisplayMode
        guard mode != .iconOnly,
              let srv = viewModel.activeServer,
              let m = viewModel.metricsByID[srv.id],
              m.isOnline else {
            button.title = ""
            return
        }
        let useF = viewModel.settings.temperatureUnit == .fahrenheit
        let useBits = viewModel.settings.networkUnit == .bitsPerSec
        switch mode {
        case .iconOnly:
            button.title = ""
        case .cpu:
            button.title = " \(Int(m.cpuUsagePercent.rounded()))%"
        case .cpuAndTemp:
            if let t = m.cpuTempCelsius {
                button.title = " \(Int(m.cpuUsagePercent.rounded()))% · \(MetricsFormatter.formatTemp(t, fahrenheit: useF))"
            } else {
                button.title = " \(Int(m.cpuUsagePercent.rounded()))%"
            }
        case .network:
            if let rx = m.netRxBytesPerSec {
                button.title = " ↓\(MetricsFormatter.formatRate(rx, inBits: useBits))"
            } else {
                button.title = ""
            }
        }
    }

    @objc private func handleStatusBarClick(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else { return }
        if event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            popover.performClose(nil)
            showContextMenu(from: sender)
        } else {
            togglePopover(from: sender)
        }
    }

    private func togglePopover(from button: NSStatusBarButton) {
        if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    private func showContextMenu(from button: NSStatusBarButton) {
        let lang = viewModel.lang
        let menu = NSMenu()

        let openItem = NSMenuItem(title: L10n.t(.openApp, lang: lang), action: #selector(menuOpenApp), keyEquivalent: "")
        openItem.target = self
        menu.addItem(openItem)

        let settingsItem = NSMenuItem(title: L10n.t(.settings, lang: lang) + "…", action: #selector(menuOpenSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let refreshItem = NSMenuItem(title: L10n.t(.refresh, lang: lang), action: #selector(menuRefresh), keyEquivalent: "r")
        refreshItem.target = self
        menu.addItem(refreshItem)

        menu.addItem(.separator())

        let loginItem = NSMenuItem(title: L10n.t(.launchAtLogin, lang: lang), action: #selector(menuToggleLaunchAtLogin), keyEquivalent: "")
        loginItem.target = self
        loginItem.state = LaunchAtLoginManager.isEnabled ? .on : .off
        menu.addItem(loginItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: L10n.t(.quitApp, lang: lang), action: #selector(menuQuit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem?.menu = menu
        button.performClick(nil)
        statusItem?.menu = nil
    }

    @objc private func menuOpenApp() { openMainWindow() }
    @objc private func menuOpenSettings() { openSettings() }
    @objc private func menuRefresh() { Task { await viewModel.refreshAll() } }
    @objc private func menuToggleLaunchAtLogin() {
        LaunchAtLoginManager.setEnabled(!LaunchAtLoginManager.isEnabled)
    }
    @objc private func menuQuit() { NSApp.terminate(nil) }
}

@MainActor
final class RackPulseAppDelegate: NSObject, NSApplicationDelegate {
    var statusBarController: StatusBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let iconURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let icon = NSImage(contentsOf: iconURL) {
            NSApp.applicationIconImage = icon
        }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleWindowWillClose),
            name: NSWindow.willCloseNotification,
            object: nil
        )
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            self.syncDockVisibility()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    @objc private func handleWindowWillClose(_ notification: Notification) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            self.syncDockVisibility()
        }
    }

    func syncDockVisibility() {
        let hasVisibleMainWindow = NSApp.windows.contains { win in
            win.isVisible && win.canBecomeMain && !(win.className.contains("StatusBar")) && !(win.className.contains("Popover"))
        }
        let target: NSApplication.ActivationPolicy = hasVisibleMainWindow ? .regular : .accessory
        if NSApp.activationPolicy() != target {
            NSApp.setActivationPolicy(target)
        }
    }
}
#endif

@main
struct RackPulseApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(RackPulseAppDelegate.self) private var appDelegate
    @Environment(\.openWindow) private var openWindow
    #endif
    @State private var viewModel = ServerViewModel()

    var body: some Scene {
        WindowGroup(id: "main") {
            ServerListView(viewModel: viewModel)
                .onAppear {
                    viewModel.startBackgroundPolling()
                    #if os(macOS)
                    if appDelegate.statusBarController == nil {
                        appDelegate.statusBarController = StatusBarController(
                            viewModel: viewModel,
                            openMainWindow: {
                                NSApp.setActivationPolicy(.regular)
                                openWindow(id: "main")
                                NSApp.activate(ignoringOtherApps: true)
                            },
                            openSettings: {
                                viewModel.showSettingsSheet = true
                                NSApp.setActivationPolicy(.regular)
                                openWindow(id: "main")
                                NSApp.activate(ignoringOtherApps: true)
                            }
                        )
                    }
                    NSApp.setActivationPolicy(.regular)
                    NSApp.activate(ignoringOtherApps: true)
                    #endif
                }
                .onOpenURL { url in
                    viewModel.handleDeepLink(url)
                    #if os(macOS)
                    NSApp.setActivationPolicy(.regular)
                    NSApp.activate(ignoringOtherApps: true)
                    #endif
                }
                .sheet(
                    isPresented: Binding(
                        get: { viewModel.pendingPowerConfirm != nil },
                        set: { if !$0 { viewModel.pendingPowerConfirm = nil } }
                    )
                ) {
                    if let pending = viewModel.pendingPowerConfirm {
                        ConfirmPowerView(
                            server: pending.server,
                            action: pending.action,
                            onConfirm: {
                                Task { await viewModel.executePower(pending.action, on: pending.server) }
                                viewModel.pendingPowerConfirm = nil
                            },
                            onCancel: {
                                viewModel.pendingPowerConfirm = nil
                            }
                        )
                    }
                }
        }
        #if os(macOS)
        .defaultSize(width: 840, height: 640)
        #endif
    }
}
