import RackPulseCore
import SwiftUI
#if os(macOS)
import AppKit
import UniformTypeIdentifiers
#endif

enum PreviewWidgetSize: String, CaseIterable, Identifiable {
    case small = "S"
    case medium = "M"
    case large = "L"

    var id: String { rawValue }

    var dimensions: CGSize {
        switch self {
        case .small: return CGSize(width: 170, height: 170)
        case .medium: return CGSize(width: 344, height: 170)
        case .large: return CGSize(width: 344, height: 320)
        }
    }

    var maxMetricsCapacity: Int {
        switch self {
        case .small: return 4
        case .medium: return 6
        case .large: return 8
        }
    }
}

enum SettingsTab: String, CaseIterable, Identifiable {
    case widget
    case app

    var id: String { rawValue }

    func title(lang: AppLanguage) -> String {
        switch (self, lang) {
        case (.widget, .ru): return "Виджет"
        case (.widget, .uk): return "Віджет"
        case (.widget, .de): return "Widget"
        case (.widget, .en): return "Widget"
        case (.app, .ru): return "Приложение"
        case (.app, .uk): return "Застосунок"
        case (.app, .de): return "App"
        case (.app, .en): return "App"
        }
    }
}

struct SettingsView: View {
    @Bindable var viewModel: ServerViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var selectedTab: SettingsTab = .widget
    @State private var draft: AppSettings
    @State private var selectedPresetID: UUID
    @State private var draftPowerPolicy: PowerPolicy
    @State private var previewSize: PreviewWidgetSize = .medium
    #if os(macOS)
    @State private var launchAtLogin: Bool = LaunchAtLoginManager.isEnabled
    @State private var newCustomActionName = ""
    @State private var newCustomActionCommand = ""
    #endif

    init(viewModel: ServerViewModel) {
        self.viewModel = viewModel
        let initial = viewModel.settings
        self._draft = State(initialValue: initial)
        self._selectedPresetID = State(initialValue: initial.defaultPreset.id)
        self._draftPowerPolicy = State(initialValue: viewModel.activeServer?.powerPolicy ?? .twoStepWidget)
    }

    private var lang: AppLanguage { draft.language }

    private var currentPresetIndex: Int {
        draft.presets.firstIndex(where: { $0.id == selectedPresetID }) ?? 0
    }

    private var currentPresetBinding: Binding<WidgetPreset> {
        Binding(
            get: { draft.presets[currentPresetIndex] },
            set: { updated in
                draft.presets[currentPresetIndex] = updated
                draft.activePresetID = updated.id
                draft.syncTopLevelFromActivePreset()
            }
        )
    }

    var body: some View {
        NavigationStack {
            #if os(macOS)
            VStack(spacing: 0) {
                HStack {
                    Picker("", selection: $selectedTab) {
                        ForEach(SettingsTab.allCases) { tab in
                            Text(tab.title(lang: lang)).tag(tab)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 280)
                }
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .background(.bar)

                Divider()

                if selectedTab == .widget {
                    HStack(spacing: 0) {
                        widgetSettingsForm
                            .frame(width: 380)
                            .clipped()
                        Divider()
                        rightStickyPreviewPane
                            .frame(width: 400)
                    }
                } else {
                    VStack(spacing: 0) {
                        appSettingsForm
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        Divider()
                        HStack(spacing: 12) {
                            Spacer()
                            Button(L10n.t(.cancel, lang: lang)) {
                                dismiss()
                            }
                            .buttonStyle(.bordered)

                            Button(L10n.t(.apply, lang: lang)) {
                                applyAndDismiss()
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                        .background(Color.primary.opacity(0.03))
                    }
                }
            }
            .frame(width: 780, height: 600)
            #else
            widgetSettingsForm
            #endif
        }
    }

    private func applyAndDismiss() {
        draft.activePresetID = selectedPresetID
        draft.syncTopLevelFromActivePreset()
        viewModel.saveSettings(draft)
        if var active = viewModel.activeServer, active.powerPolicy != draftPowerPolicy {
            active.powerPolicy = draftPowerPolicy
            try? viewModel.saveServer(active, secret: nil)
        }
        #if os(macOS)
        LaunchAtLoginManager.setEnabled(launchAtLogin)
        #endif
        dismiss()
    }

    // MARK: - Widget Settings Form

    private var widgetSettingsForm: some View {
        let preset = currentPresetBinding

        return Form {
            // Multi-Widget Presets
            Section(L10n.t(.widgetPresets, lang: lang)) {
                HStack {
                    Picker("", selection: $selectedPresetID) {
                        ForEach(draft.presets) { p in
                            Text(p.name).tag(p.id)
                        }
                    }
                    .labelsHidden()

                    Button {
                        let newP = WidgetPreset(
                            name: "\(L10n.t(.newPreset, lang: lang)) \(draft.presets.count + 1)",
                            graphicStyle: .numbers,
                            visibleMetrics: [.network, .latency],
                            showRefreshButton: true,
                            showPingButton: true,
                            showRebootButton: false,
                            showShutdownButton: false,
                            compactCornerButtons: true
                        )
                        draft.presets.append(newP)
                        selectedPresetID = newP.id
                    } label: {
                        Image(systemName: "plus")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help(L10n.t(.newPreset, lang: lang))

                    if draft.presets.count > 1 {
                        Button(role: .destructive) {
                            draft.presets.removeAll { $0.id == selectedPresetID }
                            selectedPresetID = draft.presets.first?.id ?? UUID()
                            draft.activePresetID = selectedPresetID
                            draft.syncTopLevelFromActivePreset()
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }

                TextField(L10n.t(.presetName, lang: lang), text: preset.name)
            }

            // Style & Theme
            Section(L10n.t(.widgetStyle, lang: lang)) {
                Picker(L10n.t(.widgetStyle, lang: lang), selection: preset.graphicStyle) {
                    ForEach(WidgetGraphicStyle.allCases) { style in
                        Text(style.title(lang: lang)).tag(style)
                    }
                }
                .pickerStyle(.menu)

                Picker(L10n.t(.widgetTheme, lang: lang), selection: preset.theme) {
                    ForEach(WidgetTheme.allCases) { theme in
                        Text(theme.title(lang: lang)).tag(theme)
                    }
                }
                .pickerStyle(.menu)
            }

            // Metrics with ↑ / ↓ custom ordering
            Section(L10n.t(.widgetMetrics, lang: lang)) {
                let order = WidgetPreset.normalizedOrder(preset.wrappedValue.metricOrder)
                ForEach(Array(order.enumerated()), id: \.element.id) { idx, option in
                    HStack(spacing: 6) {
                        Button {
                            guard idx > 0 else { return }
                            var copy = preset.wrappedValue
                            var newOrder = WidgetPreset.normalizedOrder(copy.metricOrder)
                            newOrder.swapAt(idx, idx - 1)
                            copy.metricOrder = newOrder
                            preset.wrappedValue = copy
                        } label: {
                            Image(systemName: "chevron.up").font(.caption2)
                        }
                        .buttonStyle(.borderless)
                        .disabled(idx == 0)

                        Button {
                            guard idx < order.count - 1 else { return }
                            var copy = preset.wrappedValue
                            var newOrder = WidgetPreset.normalizedOrder(copy.metricOrder)
                            newOrder.swapAt(idx, idx + 1)
                            copy.metricOrder = newOrder
                            preset.wrappedValue = copy
                        } label: {
                            Image(systemName: "chevron.down").font(.caption2)
                        }
                        .buttonStyle(.borderless)
                        .disabled(idx == order.count - 1)

                        Toggle(
                            option.title(lang: lang),
                            isOn: Binding(
                                get: { preset.wrappedValue.visibleMetrics.contains(option) },
                                set: { enabled in
                                    var copy = preset.wrappedValue
                                    if enabled {
                                        copy.visibleMetrics.insert(option)
                                    } else if copy.visibleMetrics.count > 1 {
                                        copy.visibleMetrics.remove(option)
                                    }
                                    preset.wrappedValue = copy
                                }
                            )
                        )
                    }
                }
            }

            // Disk selector
            let availableDisks = viewModel.activeServer.flatMap { viewModel.metricsByID[$0.id]?.disks } ?? []
            if !availableDisks.isEmpty {
                Section(L10n.t(.widgetDisk, lang: lang)) {
                    Picker(L10n.t(.widgetDisk, lang: lang), selection: preset.selectedDiskMount) {
                        Text(L10n.t(.allDisks, lang: lang)).tag(String?.none)
                        ForEach(availableDisks) { d in
                            Text("\(d.mount) (\(MetricsFormatter.formatBytes(d.totalBytes)))")
                                .tag(Optional(d.mount))
                        }
                    }
                }
            }

            // Buttons
            Section(L10n.t(.widgetButtons, lang: lang)) {
                Toggle(L10n.t(.compactButtons, lang: lang), isOn: preset.compactCornerButtons)
                Toggle(L10n.t(.showRefresh, lang: lang), isOn: preset.showRefreshButton)
                Toggle(L10n.t(.showPing, lang: lang), isOn: preset.showPingButton)
                if preset.wrappedValue.showPingButton || preset.wrappedValue.shows(.latency) {
                    Picker(L10n.t(.pingDisplayMode, lang: lang), selection: preset.pingDisplayMode) {
                        ForEach(PingDisplayMode.allCases) { mode in
                            Text(mode.title(lang: lang)).tag(mode)
                        }
                    }
                    .pickerStyle(.menu)
                }
                Toggle(L10n.t(.showReboot, lang: lang), isOn: preset.showRebootButton)
                Toggle(L10n.t(.showShutdown, lang: lang), isOn: preset.showShutdownButton)
            }
        }
        .formStyle(.grouped)
        .navigationTitle(L10n.t(.settings, lang: lang))
    }

    // MARK: - App Settings Form (Quick Actions, Units, Menu Bar, Alerts, Backup)

    private var appSettingsForm: some View {
        Form {
            // Global Settings & Units
            Section(L10n.t(.unitsSection, lang: lang)) {
                Picker(L10n.t(.language, lang: lang), selection: $draft.language) {
                    ForEach(AppLanguage.allCases) { item in
                        Text(item.displayName).tag(item)
                    }
                }
                Picker(L10n.t(.refreshInterval, lang: lang), selection: $draft.refreshIntervalMinutes) {
                    ForEach(AppSettings.availableIntervals, id: \.self) { mins in
                        Text(L10n.intervalLabel(minutes: mins, lang: lang)).tag(mins)
                    }
                }
                Picker(L10n.t(.tempUnit, lang: lang), selection: $draft.temperatureUnit) {
                    ForEach(TemperatureUnit.allCases) { u in
                        Text(u.rawValue).tag(u)
                    }
                }
                Picker(L10n.t(.netUnit, lang: lang), selection: $draft.networkUnit) {
                    ForEach(NetworkSpeedUnit.allCases) { u in
                        Text(u.rawValue).tag(u)
                    }
                }
            }

            // Alerts & Thresholds
            Section(L10n.t(.alertsSection, lang: lang)) {
                Toggle(L10n.t(.enableAlerts, lang: lang), isOn: $draft.thresholds.alertsEnabled)
                    .onChange(of: draft.thresholds.alertsEnabled) { _, on in
                        if on { viewModel.requestNotificationPermission() }
                    }
                Stepper("\(L10n.t(.warnThreshold, lang: lang)): \(Int(draft.thresholds.warningPercent))%", value: $draft.thresholds.warningPercent, in: 30...85, step: 5)
                Stepper("\(L10n.t(.critThreshold, lang: lang)): \(Int(draft.thresholds.criticalPercent))%", value: $draft.thresholds.criticalPercent, in: 50...98, step: 5)
                Stepper("\(L10n.t(.tempThreshold, lang: lang)): \(Int(draft.thresholds.criticalTempCelsius))°C", value: $draft.thresholds.criticalTempCelsius, in: 50...105, step: 5)
            }

            if let active = viewModel.activeServer {
                Section("\(L10n.t(.powerSafety, lang: lang)) (\(active.name))") {
                    Picker(L10n.t(.powerPolicy, lang: lang), selection: $draftPowerPolicy) {
                        ForEach(PowerPolicy.allCases) { policy in
                            Text(policy.displayName).tag(policy)
                        }
                    }
                }
            }

            #if os(macOS)
            Section(lang == .ru ? "Быстрые команды (только в приложении)" : lang == .uk ? "Швидкі команди (лише в застосунку)" : lang == .de ? "Schnellaktionen (nur App)" : "Quick Actions (App Only)") {
                ForEach(QuickActionOption.allCases) { option in
                    Toggle(isOn: Binding(
                        get: { draft.enabledQuickActions.contains(option) },
                        set: { on in
                            if on { draft.enabledQuickActions.insert(option) }
                            else { draft.enabledQuickActions.remove(option) }
                        }
                    )) {
                        Label(option.title(lang: lang), systemImage: option.systemImage)
                    }
                }

                Divider()

                ForEach(draft.customQuickActions) { item in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name).font(.subheadline.weight(.medium))
                            Text(item.command)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Button(role: .destructive) {
                            draft.customQuickActions.removeAll { $0.id == item.id }
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                    }
                }

                HStack(spacing: 8) {
                    TextField(lang == .ru ? "Название (напр. Backup)" : "Name (e.g. Backup)", text: $newCustomActionName)
                    TextField(lang == .ru ? "SSH-команда" : "SSH command", text: $newCustomActionCommand)
                    Button {
                        let name = newCustomActionName.trimmingCharacters(in: .whitespacesAndNewlines)
                        let cmd = newCustomActionCommand.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !name.isEmpty, !cmd.isEmpty else { return }
                        draft.customQuickActions.append(CustomQuickAction(name: name, command: cmd))
                        newCustomActionName = ""
                        newCustomActionCommand = ""
                    } label: {
                        Image(systemName: "plus.circle.fill")
                    }
                    .buttonStyle(.borderless)
                    .disabled(newCustomActionName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || newCustomActionCommand.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }

            Section(L10n.t(.menuBarSection, lang: lang)) {
                Toggle(L10n.t(.showMenuBar, lang: lang), isOn: $draft.showMenuBarExtra)
                if draft.showMenuBarExtra {
                    Picker(L10n.t(.menuBarDisplay, lang: lang), selection: $draft.menuBarDisplayMode) {
                        ForEach(MenuBarDisplayMode.allCases) { m in
                            Text(m.title(lang: lang)).tag(m)
                        }
                    }
                    .pickerStyle(.menu)
                }
                Toggle(L10n.t(.launchAtLogin, lang: lang), isOn: $launchAtLogin)
            }

            Section(L10n.t(.backupSection, lang: lang)) {
                HStack(spacing: 10) {
                    Button(L10n.t(.exportBackup, lang: lang), systemImage: "square.and.arrow.up") {
                        let panel = NSSavePanel()
                        panel.allowedContentTypes = [.json]
                        panel.nameFieldStringValue = "rackpulse-backup.json"
                        if panel.runModal() == .OK, let url = panel.url,
                           let data = try? viewModel.exportBackupData() {
                            try? data.write(to: url, options: [.atomic])
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button(L10n.t(.importBackup, lang: lang), systemImage: "square.and.arrow.down") {
                        let panel = NSOpenPanel()
                        panel.allowedContentTypes = [.json]
                        if panel.runModal() == .OK, let url = panel.url,
                           let data = try? Data(contentsOf: url) {
                            try? viewModel.importBackupData(data)
                            draft = viewModel.settings
                            selectedPresetID = draft.defaultPreset.id
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
            #endif
        }
        .formStyle(.grouped)
        .navigationTitle(L10n.t(.settings, lang: lang))
    }

    // MARK: - Right Sticky Live Preview Pane

    private var rightStickyPreviewPane: some View {
        let preset = draft.presets[currentPresetIndex]
        let count = preset.orderedMetrics.count
        let cap = previewSize.maxMetricsCapacity
        let fits = count <= cap

        return VStack(spacing: 16) {
            Text(L10n.t(.widgetPreview, lang: lang))
                .font(.headline)

            Picker("", selection: $previewSize) {
                Text("Small").tag(PreviewWidgetSize.small)
                Text("Medium").tag(PreviewWidgetSize.medium)
                Text("Large").tag(PreviewWidgetSize.large)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(maxWidth: 260)

            Spacer(minLength: 0)

            SettingsWidgetPreviewCard(
                size: previewSize,
                preset: preset,
                lang: lang,
                serverName: viewModel.activeServer?.name ?? "hp-server",
                metrics: viewModel.activeServer.flatMap { viewModel.metricsByID[$0.id] } ?? .sample(),
                history: viewModel.activeServer.flatMap { viewModel.historyByID[$0.id] } ?? [],
                powerEnabled: draftPowerPolicy != .readOnly
            )
            .animation(.easeInOut(duration: 0.2), value: previewSize)

            HStack(spacing: 6) {
                Image(systemName: fits ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(fits ? .green : .orange)
                Text(fits ? "\(count)/\(cap) metrics fit in \(previewSize.rawValue)" : "\(count) selected — \(previewSize.rawValue) shows first \(cap)")
                    .font(.caption)
                    .foregroundStyle(fits ? Color.secondary : Color.orange)
            }

            Spacer(minLength: 0)

            Divider()

            HStack(spacing: 12) {
                Spacer()
                Button(L10n.t(.cancel, lang: lang)) {
                    dismiss()
                }
                .buttonStyle(.bordered)

                Button(L10n.t(.apply, lang: lang)) {
                    applyAndDismiss()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .background(Color.primary.opacity(0.03))
    }
}

// MARK: - Live Miniature Preview Card (Matches Real WidgetKit Renderer)

private struct SettingsWidgetPreviewCard: View {
    let size: PreviewWidgetSize
    let preset: WidgetPreset
    let lang: AppLanguage
    let serverName: String
    let metrics: ServerMetrics
    let history: [HistoryPoint]
    let powerEnabled: Bool

    private var activeButtons: [(String, String, Color)] {
        var list: [(String, String, Color)] = []
        if preset.showRefreshButton { list.append((L10n.t(.refresh, lang: lang), "arrow.clockwise", .blue)) }
        if preset.showPingButton { list.append((L10n.t(.pingTest, lang: lang), "antenna.radiowaves.left.and.right", .teal)) }
        if powerEnabled && preset.showRebootButton { list.append((L10n.t(.reboot, lang: lang), "arrow.triangle.2.circlepath", .orange)) }
        if powerEnabled && preset.showShutdownButton { list.append((L10n.t(.shutdown, lang: lang), "power", .red)) }
        return list
    }

    var body: some View {
        let items = Array(preset.orderedMetrics.prefix(size.maxMetricsCapacity))
        let showsBottom = size != .small && !preset.compactCornerButtons && activeButtons.count >= 2
        let showsCorner = (size == .small && !activeButtons.isEmpty)
            || (size != .small && (activeButtons.count == 1 || (preset.compactCornerButtons && !activeButtons.isEmpty)))

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Circle().fill(Color.green).frame(width: 7, height: 7)
                Text(serverName).font(.caption.bold()).lineLimit(1)
                Spacer()
                if (preset.showPingButton || preset.shows(.latency)), let ms = metrics.latencyMs {
                    let netMs = metrics.internetLatencyMs ?? 6
                    HStack(spacing: 3) {
                        if preset.pingDisplayMode != .server {
                            Image(systemName: "globe").font(.system(size: 8, weight: .bold)).foregroundStyle(.green)
                        }
                        switch preset.pingDisplayMode {
                        case .internet:
                            Text("\(netMs) ms")
                        case .server:
                            Text("\(ms) ms")
                        case .both:
                            Text(size == .small ? "\(netMs) ms" : "\(ms) / \(netMs) ms")
                        }
                    }
                    .font(.system(size: 8.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Color.primary.opacity(0.06), in: Capsule())
                }
                if showsCorner {
                    let cornerList = size == .small ? Array(activeButtons.prefix(2)) : activeButtons
                    HStack(spacing: 3) {
                        ForEach(Array(cornerList.enumerated()), id: \.offset) { _, btn in
                            Image(systemName: btn.1)
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(btn.2)
                                .frame(width: 18, height: 18)
                                .background(btn.2.opacity(0.18), in: Circle())
                        }
                    }
                }
            }

            Spacer(minLength: 0)

            if preset.graphicStyle == .numbers {
                let cols = size == .small ? (items.count <= 2 ? 1 : 2) : (items.count <= 3 ? items.count : (size == .medium ? 3 : 2))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: max(cols, 1)), spacing: 5) {
                    ForEach(items) { m in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(m.title(lang: lang)).font(.system(size: 8, weight: .semibold)).foregroundStyle(.secondary)
                            Text(valText(m)).font(.system(size: items.count == 1 ? 18 : 12, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(valColor(m)).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(6)
                        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7))
                    }
                }
            } else if preset.graphicStyle == .gauges {
                let pcts = items.filter { pctVal($0) != nil }
                let others = items.filter { pctVal($0) == nil }
                if !pcts.isEmpty {
                    HStack(spacing: 8) {
                        ForEach(pcts) { m in
                            previewRing(m.title(lang: lang), pctVal(m) ?? 0)
                        }
                    }
                }
                if !others.isEmpty {
                    HStack(spacing: 5) {
                        ForEach(others.prefix(3)) { m in
                            VStack(alignment: .leading, spacing: 1) {
                                Text(m.title(lang: lang)).font(.system(size: 8, weight: .semibold)).foregroundStyle(.secondary)
                                Text(valText(m)).font(.system(size: 10, weight: .bold).monospacedDigit()).foregroundStyle(valColor(m)).lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(5)
                            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6))
                        }
                    }
                }
            } else if preset.graphicStyle == .sparklines {
                let cols = (items.count <= 1) ? 1 : 2
                let sparkH: CGFloat = size == .small
                    ? (items.count == 1 ? 56 : (items.count <= 2 ? 26 : 16))
                    : (size == .medium ? (showsBottom ? 18 : 24) : (showsBottom ? 28 : 36))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: cols), spacing: 6) {
                    ForEach(items) { m in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(m.title(lang: lang)).font(.system(size: 8.5, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1)
                                Spacer(minLength: 2)
                                Text(valText(m)).font(.system(size: 8.5, weight: .bold).monospacedDigit()).foregroundStyle(valColor(m)).lineLimit(1)
                            }
                            if let series = historySeries(for: m), series.count >= 2 {
                                previewSparkline(series, color: valColor(m))
                                    .frame(height: sparkH)
                            } else if let pct = pctVal(m) {
                                ProgressView(value: min(max(pct, 0), 100), total: 100).tint(sev(pct))
                            }
                        }
                        .padding(5)
                        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7))
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(items) { m in
                        if let pct = pctVal(m) {
                            previewBar(m.title(lang: lang), pct)
                        } else if preset.graphicStyle == .sparklines {
                let cols = (items.count <= 1) ? 1 : 2
                let sparkH: CGFloat = size == .small
                    ? (items.count == 1 ? 56 : (items.count <= 2 ? 26 : 16))
                    : (size == .medium ? (showsBottom ? 18 : 24) : (showsBottom ? 28 : 36))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: cols), spacing: 6) {
                    ForEach(items) { m in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(m.title(lang: lang)).font(.system(size: 8.5, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1)
                                Spacer(minLength: 2)
                                Text(valText(m)).font(.system(size: 8.5, weight: .bold).monospacedDigit()).foregroundStyle(valColor(m)).lineLimit(1)
                            }
                            if let series = historySeries(for: m), series.count >= 2 {
                                previewSparkline(series, color: valColor(m))
                                    .frame(height: sparkH)
                            } else if let pct = pctVal(m) {
                                ProgressView(value: min(max(pct, 0), 100), total: 100).tint(sev(pct))
                            }
                        }
                        .padding(5)
                        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7))
                    }
                }
            } else {
                            HStack {
                                Text(m.title(lang: lang)).font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
                                Spacer()
                                Text(valText(m)).font(.system(size: 9, weight: .semibold).monospacedDigit()).foregroundStyle(valColor(m)).lineLimit(1)
                            }
                            .padding(.horizontal, 5).padding(.vertical, 2)
                            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 5))
                        }
                    }
                }
            }

            Spacer(minLength: 0)

            if showsBottom {
                HStack(spacing: 5) {
                    ForEach(Array(activeButtons.enumerated()), id: \.offset) { _, btn in
                        Label(btn.0, systemImage: btn.1)
                            .font(.system(size: 9, weight: .semibold))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                            .background(btn.2.opacity(0.16), in: RoundedRectangle(cornerRadius: 6))
                            .foregroundStyle(btn.2)
                    }
                }
            }
        }
        .padding(12)
        .frame(width: size.dimensions.width, height: size.dimensions.height)
        .background(previewThemeBackground, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(previewThemeBorder, lineWidth: 1.2))
        .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
    }

    private var previewThemeBackground: AnyShapeStyle {
        switch preset.theme {
        case .obsidianEmerald:
            return AnyShapeStyle(
                LinearGradient(
                    colors: [Color(red: 0.05, green: 0.17, blue: 0.14), Color(red: 0.04, green: 0.07, blue: 0.09)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
        case .oledBlack:
            return AnyShapeStyle(Color.black)
        case .amberTerminal:
            return AnyShapeStyle(
                LinearGradient(
                    colors: [Color(red: 0.14, green: 0.10, blue: 0.03), Color(red: 0.06, green: 0.04, blue: 0.01)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
        case .appleNative:
            return AnyShapeStyle(.regularMaterial)
        }
    }

    private var previewThemeBorder: Color {
        switch preset.theme {
        case .obsidianEmerald: return Color(red: 0.19, green: 0.84, blue: 0.45).opacity(0.35)
        case .oledBlack: return Color.white.opacity(0.22)
        case .amberTerminal: return Color(red: 1.0, green: 0.72, blue: 0.12).opacity(0.45)
        case .appleNative: return Color.primary.opacity(0.14)
        }
    }

    private func pctVal(_ m: WidgetMetricOption) -> Double? {
        switch m {
        case .cpu: return metrics.cpuUsagePercent
        case .ram: return metrics.ramUsagePercent
        case .disk: return metrics.diskStats(forMount: preset.selectedDiskMount).percent
        default: return nil
        }
    }

    private func valText(_ m: WidgetMetricOption) -> String {
        switch m {
        case .cpu: return "\(Int(metrics.cpuUsagePercent.rounded()))%"
        case .ram: return "\(Int(metrics.ramUsagePercent.rounded()))%"
        case .disk: return "\(Int(metrics.diskStats(forMount: preset.selectedDiskMount).percent.rounded()))%"
        case .temp: return metrics.cpuTempCelsius.map { "\(Int($0.rounded()))°C" } ?? "—"
        case .network:
            if let rx = metrics.netRxBytesPerSec, let tx = metrics.netTxBytesPerSec {
                return "↓\(MetricsFormatter.formatRate(rx)) ↑\(MetricsFormatter.formatRate(tx))"
            }
            return "—"
        case .load: return metrics.loadAverage?.formatted ?? "—"
        case .uptime: return metrics.uptimeSeconds.map { MetricsFormatter.formatUptime($0) } ?? "—"
        case .latency: return metrics.latencyMs.map { "\($0) ms" } ?? "—"
        }
    }

    private func valColor(_ m: WidgetMetricOption) -> Color {
        switch m {
        case .cpu: return sev(metrics.cpuUsagePercent)
        case .ram: return sev(metrics.ramUsagePercent)
        case .disk: return sev(metrics.diskStats(forMount: preset.selectedDiskMount).percent)
        case .temp: return .orange
        case .network: return .teal
        case .load: return .indigo
        case .uptime: return .secondary
        case .latency: return .green
        }
    }

    private func sev(_ p: Double) -> Color {
        if preset.theme == .amberTerminal {
            return p >= 85 ? .red : Color(red: 1.0, green: 0.72, blue: 0.12)
        }
        return p >= 85 ? .red : p >= 60 ? .orange : .green
    }

    private func historySeries(for m: WidgetMetricOption) -> [Double]? {
        guard history.count >= 2 else { return nil }
        switch m {
        case .cpu: return history.map(\.cpuPercent)
        case .ram: return history.map(\.ramPercent)
        case .disk: return history.map(\.diskPercent)
        case .temp:
            let vals = history.compactMap(\.cpuTempCelsius)
            return vals.count >= 2 ? vals : nil
        case .network:
            let vals = history.compactMap(\.netRxBytesPerSec).map { Double($0) / 1024.0 }
            return vals.count >= 2 ? vals : nil
        default: return nil
        }
    }

    private func previewSparkline(_ values: [Double], color: Color) -> some View {
        GeometryReader { geo in
            let minV = max((values.min() ?? 0) * 0.85, 0)
            let maxV = max((values.max() ?? 100) * 1.1, minV + 10)
            let range = max(maxV - minV, 1)
            let padY: CGFloat = 2
            let usableH = max(geo.size.height - padY * 2, 2)
            let stepX = geo.size.width / CGFloat(max(values.count - 1, 1))
            let pts: [CGPoint] = values.enumerated().map { idx, val in
                let x = CGFloat(idx) * stepX
                let norm = min(max((val - minV) / range, 0), 1)
                return CGPoint(x: x, y: padY + usableH * (1 - CGFloat(norm)))
            }
            let linePath = Path { path in
                guard let first = pts.first else { return }
                path.move(to: first)
                for i in 1..<pts.count {
                    let prev = pts[i - 1]
                    let curr = pts[i]
                    let midX = (prev.x + curr.x) / 2
                    path.addCurve(to: curr, control1: CGPoint(x: midX, y: prev.y), control2: CGPoint(x: midX, y: curr.y))
                }
            }
            let areaPath = Path { path in
                path.addPath(linePath)
                path.addLine(to: CGPoint(x: geo.size.width, y: geo.size.height))
                path.addLine(to: CGPoint(x: 0, y: geo.size.height))
                path.closeSubpath()
            }
            ZStack {
                areaPath.fill(LinearGradient(colors: [color.opacity(0.28), color.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                linePath.stroke(color, style: StrokeStyle(lineWidth: 2.0, lineCap: .round, lineJoin: .round))
            }
            .clipped()
        }
    }

    private func previewBar(_ label: String, _ pct: Double) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(label).font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
                Spacer()
                Text("\(Int(pct.rounded()))%").font(.system(size: 9).monospacedDigit())
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.14))
                    Capsule().fill(sev(pct))
                        .frame(width: max(6, geo.size.width * CGFloat(min(max(pct, 0), 100) / 100)))
                }
            }
            .frame(height: 5)
        }
    }

    private func previewRing(_ label: String, _ pct: Double) -> some View {
        VStack(spacing: 2) {
            ZStack {
                Circle().stroke(Color.primary.opacity(0.12), lineWidth: 4)
                Circle()
                    .trim(from: 0, to: CGFloat(min(max(pct, 0), 100) / 100))
                    .stroke(sev(pct), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(Int(pct.rounded()))%").font(.system(size: 9, weight: .bold).monospacedDigit())
            }
            .frame(width: size == .small ? 36 : 46, height: size == .small ? 36 : 46)
            Text(label).font(.system(size: 8, weight: .semibold)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}
