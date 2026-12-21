import RackPulseCore
import SwiftUI

struct ServerListView: View {
    @Bindable var viewModel: ServerViewModel
    @State private var showAddManual = false
    @State private var showDiscovery = false
    @State private var showQRImport = false

    private var lang: AppLanguage { viewModel.lang }

    var body: some View {
        NavigationStack {
            Group {
                if let server = viewModel.activeServer {
                    ServerDetailView(server: server, viewModel: viewModel)
                        .id(server.id)
                } else {
                    VStack(spacing: 12) {
                        if let banner = viewModel.statusBanner {
                            Text(banner)
                                .font(.footnote)
                                .foregroundStyle(.red)
                                .padding(.horizontal)
                        }
                        ContentUnavailableView {
                            Label(L10n.t(.noServers, lang: lang), systemImage: "server.rack")
                        } description: {
                            Text("Add a Linux server via RackPulse Agent, SSH, QR code, LAN Bonjour, or Tailscale.")
                        } actions: {
                            Button(L10n.t(.manualSetup, lang: lang)) { showAddManual = true }
                                .buttonStyle(.borderedProminent)
                            Button(L10n.t(.qrPairing, lang: lang)) { showQRImport = true }
                                .buttonStyle(.bordered)
                            Button(L10n.t(.discoverNetwork, lang: lang)) { showDiscovery = true }
                                .buttonStyle(.bordered)
                        }
                    }
                }
            }
            .navigationTitle(viewModel.activeServer?.name ?? "RackPulse")
            .toolbar {
                if viewModel.servers.count > 1, let active = viewModel.activeServer {
                    ToolbarItem(placement: .principal) {
                        Menu {
                            ForEach(viewModel.servers) { srv in
                                let isPrimary = viewModel.settings.primaryServerID == srv.id
                                let isOnline = viewModel.metricsByID[srv.id]?.isOnline == true
                                Button {
                                    viewModel.selectedServerID = srv.id
                                } label: {
                                    HStack {
                                        Text("\(isOnline ? "● " : "○ ")\(srv.name)\(isPrimary ? " ★" : "")")
                                        if srv.id == active.id {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(viewModel.metricsByID[active.id]?.isOnline == true ? Color.green : Color.red)
                                    .frame(width: 8, height: 8)
                                Text(active.name).font(.headline)
                                Image(systemName: "chevron.down")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(.quaternary.opacity(0.6), in: Capsule())
                        }
                    }
                }

                ToolbarItem(placement: .automatic) {
                    Button {
                        viewModel.showSettingsSheet = true
                    } label: {
                        Label(L10n.t(.settings, lang: lang), systemImage: "gearshape")
                    }
                }
                ToolbarItem(placement: .automatic) {
                    Button {
                        Task { await viewModel.refreshAll() }
                    } label: {
                        if viewModel.isRefreshing {
                            ProgressView().controlSize(.small)
                        } else {
                            Label(L10n.t(.refresh, lang: lang), systemImage: "arrow.clockwise")
                        }
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button(L10n.t(.manualSetup, lang: lang), systemImage: "plus.square") { showAddManual = true }
                        Button(L10n.t(.qrPairing, lang: lang), systemImage: "qrcode") { showQRImport = true }
                        Button(L10n.t(.discoverNetwork, lang: lang), systemImage: "dot.radiowaves.left.and.right") { showDiscovery = true }
                    } label: {
                        Label(L10n.t(.addServer, lang: lang), systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $showAddManual) {
                AddServerManualView(viewModel: viewModel)
            }
            .sheet(isPresented: $showQRImport) {
                AddServerQRView(viewModel: viewModel)
            }
            .sheet(isPresented: $showDiscovery) {
                DiscoverServersView(viewModel: viewModel)
            }
            .sheet(isPresented: $viewModel.showSettingsSheet) {
                SettingsView(viewModel: viewModel)
            }
            .task(id: viewModel.settings.refreshIntervalMinutes) {
                await viewModel.refreshAll()
                let seconds = UInt64(max(viewModel.settings.refreshIntervalMinutes, 1)) * 60
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: seconds * 1_000_000_000)
                    guard !Task.isCancelled else { break }
                    await viewModel.refreshAll()
                }
            }
        }
    }
}

// MARK: - Modern Interactive Server Dashboard

struct ServerDetailView: View {
    let server: ServerProfile
    @Bindable var viewModel: ServerViewModel
    @State private var powerPolicy: PowerPolicy
    @State private var macAddressText: String
    @State private var sshUserText: String
    @State private var webURLText: String
    @State private var exportedURI: String?
    @State private var expandedDiskIDs: Set<String> = []

    init(server: ServerProfile, viewModel: ServerViewModel) {
        self.server = server
        self.viewModel = viewModel
        self._powerPolicy = State(initialValue: server.powerPolicy)
        self._macAddressText = State(initialValue: server.macAddress ?? "")
        self._sshUserText = State(initialValue: server.username ?? server.sshFallback?.username ?? "")
        self._webURLText = State(initialValue: server.webURL ?? "")
    }

    private var lang: AppLanguage { viewModel.lang }
    private var metrics: ServerMetrics? { viewModel.metricsByID[server.id] }
    private var isPrimary: Bool {
        viewModel.settings.primaryServerID == server.id || (viewModel.settings.primaryServerID == nil && viewModel.servers.first?.id == server.id)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if let banner = viewModel.statusBanner {
                    HStack {
                        Image(systemName: "info.circle.fill").foregroundStyle(.blue)
                        Text(banner).font(.footnote)
                        Spacer()
                        Button("OK") { viewModel.statusBanner = nil }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                    }
                    .padding(12)
                    .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
                }

                // Hero Status Banner
                heroHeaderCard

                // 4 Interactive KPI Ring Cards
                if let m = metrics, m.isOnline {
                    kpiGrid(m)
                }

                // Centered Power Controls (Refresh/Ping/Wake always visible; Reboot/Shutdown gated by powerPolicy)
                powerCard

                #if os(macOS)
                if !viewModel.settings.enabledQuickActions.isEmpty || !viewModel.settings.customQuickActions.isEmpty {
                    quickActionsCard
                }
                #endif

                // Live Swift Charts
                VStack(alignment: .leading, spacing: 10) {
                    ServerChartsSection(server: server, viewModel: viewModel)
                }
                .padding(14)
                .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 14))

                // Interactive Multi-Disk & Health Breakdown
                if let m = metrics, let disks = m.disks, !disks.isEmpty {
                    disksCard(disks: disks, aggregateUsed: m.totalDiskUsedBytes, aggregateTotal: m.totalDiskTotalBytes, aggregatePct: m.totalDiskUsagePercent)
                }

                // System Info + Connection & Safety
                HStack(alignment: .top, spacing: 14) {
                    if let sys = metrics?.systemInfo {
                        systemInfoCard(sys)
                    }
                    connectionCard
                }
            }
            .padding(18)
        }
    }

    private var heroHeaderCard: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill((metrics?.isOnline == true ? Color.green : Color.red).opacity(0.18))
                    .frame(width: 44, height: 44)
                Image(systemName: "server.rack")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(metrics?.isOnline == true ? .green : .red)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(server.name).font(.title2.bold())
                    Text(metrics?.isOnline == true ? L10n.t(.online, lang: lang).uppercased() : L10n.t(.offline, lang: lang).uppercased())
                        .font(.caption2.bold())
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background((metrics?.isOnline == true ? Color.green : Color.red).opacity(0.18), in: Capsule())
                        .foregroundStyle(metrics?.isOnline == true ? .green : .red)
                }
                Text("\(server.host):\(server.port) · \(server.backend.displayName)")
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 3) {
                if let up = metrics?.uptimeSeconds {
                    Label(MetricsFormatter.formatUptime(up), systemImage: "clock")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                if let ms = metrics?.latencyMs {
                    Label("\(ms) ms", systemImage: "bolt.horizontal")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(14)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.primary.opacity(0.08), lineWidth: 1))
    }

    private func kpiGrid(_ m: ServerMetrics) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 12)], spacing: 12) {
            KPIRingCard(
                title: L10n.t(.cpu, lang: lang),
                percent: m.cpuUsagePercent,
                primaryText: String(format: "%.1f%%", m.cpuUsagePercent),
                subtitle: m.cpuTempCelsius.map { String(format: "%.0f°C", $0) } ?? (m.loadAverage?.formatted ?? ""),
                accent: severityColor(m.cpuUsagePercent)
            )
            KPIRingCard(
                title: L10n.t(.ram, lang: lang),
                percent: m.ramUsagePercent,
                primaryText: "\(Int(m.ramUsagePercent.rounded()))%",
                subtitle: "\(MetricsFormatter.formatBytes(m.ramUsedBytes)) / \(MetricsFormatter.formatBytes(m.ramTotalBytes))",
                accent: severityColor(m.ramUsagePercent)
            )
            let diskStat = m.diskStats(forMount: viewModel.settings.selectedDiskMount)
            let diskTitle: String = {
                if let mount = diskStat.mountLabel {
                    return "\(L10n.t(.disk, lang: lang)) (\(mount))"
                }
                if let count = m.disks?.count, count > 1 {
                    return "\(L10n.t(.disk, lang: lang)) (\(count))"
                }
                return L10n.t(.disk, lang: lang)
            }()
            KPIRingCard(
                title: diskTitle,
                percent: diskStat.percent,
                primaryText: "\(Int(diskStat.percent.rounded()))%",
                subtitle: "\(MetricsFormatter.formatBytes(diskStat.used)) / \(MetricsFormatter.formatBytes(diskStat.total))",
                accent: severityColor(diskStat.percent)
            )
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: "network").foregroundStyle(.teal)
                    Text(L10n.t(.network, lang: lang)).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                }
                Spacer(minLength: 0)
                if let rx = m.netRxBytesPerSec, let tx = m.netTxBytesPerSec {
                    Text("↓ \(MetricsFormatter.formatRate(rx))")
                        .font(.subheadline.monospacedDigit().bold())
                        .foregroundStyle(.green)
                    Text("↑ \(MetricsFormatter.formatRate(tx))")
                        .font(.subheadline.monospacedDigit().bold())
                        .foregroundStyle(.cyan)
                } else {
                    Text("—").font(.title3).foregroundStyle(.secondary)
                }
                if let load = m.loadAverage {
                    Text("Load: \(load.formatted)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 112, alignment: .leading)
            .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 14))
        }
    }

    private var powerCard: some View {
        HStack(spacing: 12) {
            Spacer(minLength: 0)

            Button {
                Task { await viewModel.refreshAll() }
            } label: {
                if viewModel.isRefreshing {
                    ProgressView().controlSize(.small)
                        .frame(minWidth: 110)
                        .padding(.vertical, 6)
                } else {
                    Label(L10n.t(.refresh, lang: lang), systemImage: "arrow.clockwise")
                        .font(.subheadline.weight(.semibold))
                        .frame(minWidth: 110)
                        .padding(.vertical, 6)
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(.blue)
            .disabled(viewModel.isRefreshing)

            Button {
                Task { await viewModel.runPingTest(on: server) }
            } label: {
                Label(L10n.t(.pingTest, lang: lang), systemImage: "antenna.radiowaves.left.and.right")
                    .font(.subheadline.weight(.semibold))
                    .frame(minWidth: 110)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .tint(.teal)

            if metrics?.isOnline == false, let mac = server.macAddress, !mac.isEmpty {
                Button {
                    viewModel.wakeServer(server)
                } label: {
                    Label(L10n.t(.wakeServer, lang: lang), systemImage: "bolt.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(minWidth: 130)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
            }

            if server.canTriggerPower {
                Button {
                    viewModel.pendingPowerConfirm = (server, .reboot)
                } label: {
                    Label(L10n.t(.reboot, lang: lang), systemImage: "arrow.clockwise.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(minWidth: 110)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)

                Button {
                    viewModel.pendingPowerConfirm = (server, .shutdown)
                } label: {
                    Label(L10n.t(.shutdown, lang: lang), systemImage: "power.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(minWidth: 110)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
            }

            Spacer(minLength: 0)
        }
        .padding(14)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.primary.opacity(0.08), lineWidth: 1))
    }

    #if os(macOS)
    private var quickActionsCard: some View {
        let enabled = viewModel.settings.enabledQuickActions
        let customs = viewModel.settings.customQuickActions
        let columns = [GridItem(.adaptive(minimum: 148), spacing: 8)]
        return VStack(alignment: .leading, spacing: 10) {
            Label(
                lang == .ru ? "Быстрые команды" : lang == .uk ? "Швидкі команди" : lang == .de ? "Schnellaktionen" : "Quick Actions",
                systemImage: "bolt.square"
            )
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)

            LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                ForEach(QuickActionOption.allCases.filter { enabled.contains($0) }) { option in
                    if option != .copyMAC || !(server.macAddress ?? "").isEmpty {
                        Button {
                            runQuickAction(option)
                        } label: {
                            Label(option.title(lang: lang), systemImage: option.systemImage)
                                .font(.caption.weight(.medium))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 4)
                        }
                        .buttonStyle(.bordered)
                    }
                }

                ForEach(customs) { action in
                    Button {
                        viewModel.openSSHTerminal(for: server, command: action.command)
                    } label: {
                        Label(action.name, systemImage: action.systemImage)
                            .font(.caption.weight(.medium))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 4)
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .padding(14)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.primary.opacity(0.08), lineWidth: 1))
    }

    private func runQuickAction(_ option: QuickActionOption) {
        switch option {
        case .sshTerminal:
            viewModel.openSSHTerminal(for: server)
        case .copyHost:
            viewModel.copyToClipboard(server.host, label: "IP")
        case .copyMAC:
            if let mac = server.macAddress, !mac.isEmpty {
                viewModel.copyToClipboard(mac, label: "MAC")
            }
        case .openWebUI:
            viewModel.openWebUI(for: server)
        case .restartAgent:
            viewModel.openSSHTerminal(for: server, command: "sudo systemctl restart rackpulse-agent && sudo systemctl status rackpulse-agent --no-pager")
        case .dockerStatus:
            viewModel.openSSHTerminal(for: server, command: "docker ps -a --format 'table {{.Names}}\\t{{.Status}}\\t{{.Ports}}'; echo; read -n 1 -s -r -p 'Press any key to close...'")
        case .journalErrors:
            viewModel.openSSHTerminal(for: server, command: "sudo journalctl -p err -n 50 --no-pager; echo; read -n 1 -s -r -p 'Press any key to close...'")
        case .diskCleanup:
            viewModel.openSSHTerminal(for: server, command: "docker system prune -f && sudo journalctl --vacuum-time=7d; echo; read -n 1 -s -r -p 'Press any key to close...'")
        case .checkUpdates:
            viewModel.openSSHTerminal(for: server, command: "apt list --upgradable 2>/dev/null; echo; read -n 1 -s -r -p 'Press any key to close...'")
        }
    }
    #endif

    private func disksCard(disks: [DiskVolume], aggregateUsed: UInt64, aggregateTotal: UInt64, aggregatePct: Double) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(L10n.t(.disksAndHealth, lang: lang), systemImage: "internaldrive")
                    .font(.headline)
                Spacer()
                Text("\(MetricsFormatter.formatBytes(aggregateUsed)) / \(MetricsFormatter.formatBytes(aggregateTotal)) (\(String(format: "%.1f%%", aggregatePct)))")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(severityColor(aggregatePct))
            }

            ForEach(disks) { disk in
                let isExpanded = expandedDiskIDs.contains(disk.id)
                let isPinned = viewModel.settings.selectedDiskMount == disk.mount
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                if isExpanded { expandedDiskIDs.remove(disk.id) }
                                else { expandedDiskIDs.insert(disk.id) }
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(disk.mount).font(.subheadline.monospaced().bold())
                                    Text(disk.device).font(.caption.monospaced()).foregroundStyle(.secondary)
                                    Spacer()
                                    if let health = disk.health, !health.isEmpty {
                                        Text(health)
                                            .font(.caption2.bold())
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background((health == "PASSED" ? Color.green : Color.red).opacity(0.18), in: Capsule())
                                            .foregroundStyle(health == "PASSED" ? .green : .red)
                                    }
                                    if let t = disk.tempCelsius {
                                        Text("\(Int(t.rounded()))°C")
                                            .font(.caption.monospacedDigit())
                                            .foregroundStyle(.orange)
                                    }
                                    Text(String(format: "%.1f%%", disk.usedPercent))
                                        .font(.caption.monospacedDigit().bold())
                                        .foregroundStyle(severityColor(disk.usedPercent))
                                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                ProgressView(value: min(max(disk.usedPercent, 0), 100), total: 100)
                                    .tint(severityColor(disk.usedPercent))
                            }
                        }
                        .buttonStyle(.plain)

                        Button {
                            var updated = viewModel.settings
                            updated.selectedDiskMount = isPinned ? nil : disk.mount
                            viewModel.saveSettings(updated)
                        } label: {
                            Image(systemName: isPinned ? "pin.fill" : "pin")
                                .font(.caption)
                                .foregroundStyle(isPinned ? Color.accentColor : Color.secondary)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                        .help(L10n.t(.widgetDisk, lang: lang))
                    }

                    if isExpanded {
                        HStack(spacing: 16) {
                            Text("Used: \(MetricsFormatter.formatBytes(disk.usedBytes))")
                            Text("Free: \(MetricsFormatter.formatBytes(disk.totalBytes > disk.usedBytes ? disk.totalBytes - disk.usedBytes : 0))")
                            Text("Total: \(MetricsFormatter.formatBytes(disk.totalBytes))")
                            Spacer()
                            Text("FS: \(disk.fsType)")
                        }
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .padding(.top, 2)
                    }
                }
                .padding(10)
                .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 10))
            }
        }
        .padding(14)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.primary.opacity(0.08), lineWidth: 1))
    }

    private func systemInfoCard(_ sys: SystemInfo) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(L10n.t(.systemInfo, lang: lang), systemImage: "cpu")
                .font(.headline)
            if let platform = sys.platform, !platform.isEmpty {
                infoRow(L10n.t(.os, lang: lang), platform)
            }
            if let kernel = sys.kernel, !kernel.isEmpty {
                infoRow(L10n.t(.kernel, lang: lang), kernel)
            }
            if let model = sys.cpuModel, !model.isEmpty {
                infoRow("CPU", model)
            }
            if let cores = sys.cpuCores, cores > 0 {
                infoRow(L10n.t(.cores, lang: lang), "\(cores)")
            }
            if sys.swapTotalBytes > 0 {
                infoRow(L10n.t(.swap, lang: lang), "\(MetricsFormatter.formatBytes(sys.swapUsedBytes)) / \(MetricsFormatter.formatBytes(sys.swapTotalBytes))")
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 14))
    }

    private var connectionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(L10n.t(.connection, lang: lang), systemImage: "link")
                .font(.headline)

            infoRow("Host", "\(server.host):\(server.port)")
            infoRow("Backend", server.backend.displayName)

            HStack(spacing: 6) {
                Text(lang == .ru ? "SSH пользователь" : lang == .uk ? "SSH користувач" : lang == .de ? "SSH-Benutzer" : "SSH User")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                TextField("user", text: $sshUserText)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption.monospaced())
                    .frame(maxWidth: 165)
                    .onSubmit { saveConnectionFields() }
            }

            HStack(spacing: 6) {
                Text("Web UI URL")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                TextField("http://\(server.host):9000", text: $webURLText)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption.monospaced())
                    .frame(maxWidth: 165)
                    .onSubmit { saveConnectionFields() }
            }

            HStack(spacing: 6) {
                Text(L10n.t(.macAddress, lang: lang)).font(.caption).foregroundStyle(.secondary)
                Spacer()
                TextField("AA:BB:CC:DD:EE:FF", text: $macAddressText)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption.monospaced())
                    .frame(maxWidth: 165)
                    .onSubmit { saveConnectionFields() }
                if !macAddressText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button {
                        saveConnectionFields()
                        var updated = server
                        updated.macAddress = macAddressText.trimmingCharacters(in: .whitespacesAndNewlines)
                        viewModel.wakeServer(updated)
                    } label: {
                        Label(L10n.t(.wakeServer, lang: lang), systemImage: "bolt.circle.fill")
                            .font(.caption2.bold())
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                    .controlSize(.mini)
                }
            }

            HStack {
                Spacer()
                Button(L10n.t(.save, lang: lang), systemImage: "checkmark.circle") {
                    saveConnectionFields()
                    viewModel.statusBanner = lang == .ru ? "Параметры подключения сохранены." : lang == .uk ? "Параметри підключення збережено." : "Connection settings saved."
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }

            HStack(spacing: 10) {
                Spacer(minLength: 0)
                if viewModel.servers.count > 1 {
                    if isPrimary {
                        Label(L10n.t(.primaryServer, lang: lang), systemImage: "star.fill")
                            .font(.caption.bold())
                            .foregroundStyle(.yellow)
                    } else {
                        Button(L10n.t(.setAsPrimary, lang: lang), systemImage: "star") {
                            viewModel.setPrimaryServer(server)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
                Button(L10n.t(.generatePairingURI, lang: lang), systemImage: "qrcode") {
                    let token = (try? viewModel.secrets.load(for: server.id))?.apiToken
                    exportedURI = QRPayloadParser.exportURI(for: server, token: token)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button(L10n.t(.deleteServer, lang: lang), systemImage: "trash", role: .destructive) {
                    viewModel.deleteServer(server)
                }
                .buttonStyle(.bordered)
                .tint(.red)
                .controlSize(.small)
                Spacer(minLength: 0)
            }

            if let uri = exportedURI {
                Text(uri)
                    .font(.caption2.monospaced())
                    .textSelection(.enabled)
                    .padding(8)
                    .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 14))
    }

    private func saveConnectionFields() {
        var updated = server
        let mac = macAddressText.trimmingCharacters(in: .whitespacesAndNewlines)
        let user = sshUserText.trimmingCharacters(in: .whitespacesAndNewlines)
        let web = webURLText.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.macAddress = mac.isEmpty ? nil : mac
        updated.username = user.isEmpty ? nil : user
        updated.webURL = web.isEmpty ? nil : web
        try? viewModel.saveServer(updated, secret: nil)
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Spacer()
            Text(value).font(.caption.monospacedDigit()).multilineTextAlignment(.trailing)
        }
    }

    private func severityColor(_ percent: Double) -> Color {
        switch viewModel.settings.thresholds.severity(for: percent) {
        case .normal: return .green
        case .warning: return .orange
        case .critical: return .red
        }
    }
}

struct KPIRingCard: View {
    let title: String
    let percent: Double
    let primaryText: String
    let subtitle: String
    let accent: Color

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(0.1), lineWidth: 7)
                Circle()
                    .trim(from: 0, to: CGFloat(min(max(percent, 0), 100) / 100))
                    .stroke(accent, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(primaryText)
                    .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
            }
            .frame(width: 56, height: 56)

            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text(subtitle)
                    .font(.caption.monospacedDigit())
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 112)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.primary.opacity(0.08), lineWidth: 1))
    }
}
