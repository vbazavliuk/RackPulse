import RackPulseCore
import SwiftUI
import WidgetKit

// MARK: - Unified Dynamic Metric Renderer (Works for ANY subset of metrics in S / M / L)

struct DynamicWidgetBodyView: View {
    let metrics: ServerMetrics
    let history: [HistoryPoint]
    let preset: WidgetPreset
    let settings: AppSettings
    let family: WidgetFamily
    let expandedLayout: Bool

    private var lang: AppLanguage { settings.language }
    private var active: [WidgetMetricOption] { preset.orderedMetrics }

    private var maxItems: Int {
        switch family {
        case .systemSmall:
            return preset.graphicStyle == .bars ? 3 : 4
        case .systemMedium:
            if !expandedLayout {
                return preset.graphicStyle == .bars ? 3 : 4
            }
            return preset.graphicStyle == .numbers ? 6 : 4
        default:
            return 8
        }
    }

    var body: some View {
        let shown = Array(active.prefix(maxItems))
        if preset.graphicStyle == .numbers {
            numbersLayout(shown)
        } else if preset.graphicStyle == .gauges {
            gaugesLayout(shown)
        } else if preset.graphicStyle == .sparklines {
            sparklinesLayout(shown)
        } else {
            barsLayout(shown)
        }
    }

    // 1. Pure Numbers Style (crisp typography for ANY metric, including Network-only in Small!)
    private func numbersLayout(_ items: [WidgetMetricOption]) -> some View {
        let cols = family == .systemSmall ? (items.count <= 2 ? 1 : 2) : (items.count <= 3 ? items.count : (family == .systemMedium ? 3 : 2))
        let grid = Array(repeating: GridItem(.flexible(), spacing: 6), count: max(cols, 1))
        return LazyVGrid(columns: grid, alignment: .leading, spacing: family == .systemSmall ? 6 : 8) {
            ForEach(items) { metric in
                VStack(alignment: .leading, spacing: 2) {
                    Text(metricTitle(metric))
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Text(primaryValue(metric))
                        .font(.system(size: items.count == 1 ? 20 : (family == .systemSmall ? 13 : 15), weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(metricColor(metric))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if let sub = secondaryValue(metric), items.count <= 4 {
                        Text(sub)
                            .font(.system(size: 9).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(family == .systemSmall ? 6 : 8)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    // 2. Progress Bars Style (bars for % metrics + clean rows for Net / Temp / Load / Ping / Uptime)
    private func barsLayout(_ items: [WidgetMetricOption]) -> some View {
        VStack(alignment: .leading, spacing: family == .systemSmall ? 5 : (expandedLayout ? 7 : 5)) {
            ForEach(items) { metric in
                if let pct = percentValue(metric) {
                    MetricBarRow(
                        label: metricTitle(metric),
                        percent: pct,
                        detail: barDetail(metric),
                        compact: family == .systemSmall || !expandedLayout,
                        tintColor: metricColor(metric)
                    )
                } else {
                    HStack {
                        Text(metricTitle(metric))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(primaryValue(metric))
                            .font(.caption2.monospacedDigit().weight(.semibold))
                            .foregroundStyle(metricColor(metric))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .padding(.vertical, family == .systemSmall ? 2 : 3)
                    .padding(.horizontal, 6)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6))
                }
            }
        }
    }

    // 3. Circular Rings Style (strictly <= 98pt in Small/Medium so header never clips!)
    private func gaugesLayout(_ items: [WidgetMetricOption]) -> some View {
        let pctItems = items.filter { percentValue($0) != nil }
        let otherItems = items.filter { percentValue($0) == nil }
        let hasOthers = !otherItems.isEmpty
        let ringSize: CGFloat = {
            switch family {
            case .systemSmall:
                return pctItems.count == 1 ? (hasOthers ? 42 : 56) : 30
            case .systemMedium:
                if hasOthers {
                    return expandedLayout ? 38 : 32
                }
                return expandedLayout ? 50 : 40
            default:
                return expandedLayout ? 64 : 54
            }
        }()
        let showRingSubtitles = family == .systemLarge || (family == .systemMedium && !hasOthers && expandedLayout)

        return VStack(spacing: family == .systemLarge ? 8 : 4) {
            if !pctItems.isEmpty {
                if family == .systemSmall && pctItems.count >= 2 {
                    let ringPalette: [Color] = [.green, .cyan, .orange]
                    let ringData = pctItems.enumerated().map { idx, m in
                        (label: metricTitle(m), percent: percentValue(m) ?? 0, color: ringPalette[idx % ringPalette.count])
                    }
                    ConcentricRingsWidgetView(items: ringData, diameter: hasOthers ? 92 : 110)
                } else {
                    HStack(spacing: 8) {
                        ForEach(pctItems) { metric in
                            MetricRingView(
                                label: metricTitle(metric),
                                percent: percentValue(metric) ?? 0,
                                subtitle: showRingSubtitles ? secondaryValue(metric) : nil,
                                size: ringSize,
                                tintColor: metricColor(metric)
                            )
                        }
                    }
                }
            }
            if hasOthers {
                let cols = Array(repeating: GridItem(.flexible(), spacing: 5), count: min(otherItems.count, family == .systemSmall ? 1 : 2))
                LazyVGrid(columns: cols, spacing: 3) {
                    ForEach(otherItems) { metric in
                        HStack(spacing: 4) {
                            Text(metricTitle(metric))
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Spacer(minLength: 2)
                            Text(primaryValue(metric))
                                .font(.system(size: 9.5, weight: .bold).monospacedDigit())
                                .foregroundStyle(metricColor(metric))
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 5))
                    }
                }
            }
        }
    }

    // 4. Sparklines Style (2-column grid so 4 sparklines fit cleanly in Medium and 6-8 in Large!)
    private func sparklinesLayout(_ items: [WidgetMetricOption]) -> some View {
        let cols = (items.count <= 1) ? 1 : 2
        let sparkHeight: CGFloat = family == .systemSmall
            ? (items.count == 1 ? 56 : (items.count <= 2 ? 26 : 16))
            : (family == .systemMedium ? (expandedLayout ? 24 : 18) : (expandedLayout ? 36 : 28))

        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: cols), spacing: 6) {
            ForEach(items) { metric in
                let series = historySeries(for: metric)
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(metricTitle(metric))
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer(minLength: 2)
                        Text(primaryValue(metric))
                            .font(.system(size: 8.5, weight: .bold).monospacedDigit())
                            .foregroundStyle(metricColor(metric))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    if let series, series.count >= 2 {
                        MiniSparklineView(values: series, color: metricColor(metric))
                            .frame(height: sparkHeight)
                    } else if let pct = percentValue(metric) {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.primary.opacity(0.12))
                                Capsule().fill(WidgetColors.severity(pct))
                                    .frame(width: max(6, geo.size.width * CGFloat(min(max(pct, 0), 100) / 100)))
                            }
                        }
                        .frame(height: 5)
                    }
                }
                .padding(5)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7))
            }
        }
    }

    // MARK: - Metric Formatting Helpers

    private func metricTitle(_ m: WidgetMetricOption) -> String {
        if m == .disk, let mount = metrics.diskStats(forMount: preset.selectedDiskMount).mountLabel {
            return "\(L10n.t(.disk, lang: lang)) \(mount)"
        }
        return m.title(lang: lang)
    }

    private func percentValue(_ m: WidgetMetricOption) -> Double? {
        switch m {
        case .cpu: return metrics.cpuUsagePercent
        case .ram: return metrics.ramUsagePercent
        case .disk: return metrics.diskStats(forMount: preset.selectedDiskMount).percent
        default: return nil
        }
    }

    private func primaryValue(_ m: WidgetMetricOption) -> String {
        let useF = settings.temperatureUnit == .fahrenheit
        let useBits = settings.networkUnit == .bitsPerSec
        switch m {
        case .cpu: return String(format: "%.0f%%", metrics.cpuUsagePercent)
        case .ram: return String(format: "%.0f%%", metrics.ramUsagePercent)
        case .disk: return String(format: "%.0f%%", metrics.diskStats(forMount: preset.selectedDiskMount).percent)
        case .temp: return metrics.cpuTempCelsius.map { MetricsFormatter.formatTemp($0, fahrenheit: useF) } ?? "—"
        case .network:
            if let rx = metrics.netRxBytesPerSec, let tx = metrics.netTxBytesPerSec {
                return "↓\(MetricsFormatter.formatRate(rx, inBits: useBits)) ↑\(MetricsFormatter.formatRate(tx, inBits: useBits))"
            }
            return "—"
        case .load: return metrics.loadAverage?.formatted ?? "—"
        case .uptime: return metrics.uptimeSeconds.map { MetricsFormatter.formatUptime($0) } ?? "—"
        case .latency:
            if let ms = metrics.latencyMs {
                return "\(ms) ms"
            }
            return "—"
        }
    }

    private func secondaryValue(_ m: WidgetMetricOption) -> String? {
        switch m {
        case .cpu: return metrics.cpuTempCelsius.map { MetricsFormatter.formatTemp($0, fahrenheit: settings.temperatureUnit == .fahrenheit) }
        case .ram: return "\(MetricsFormatter.formatBytes(metrics.ramUsedBytes))/\(MetricsFormatter.formatBytes(metrics.ramTotalBytes))"
        case .disk:
            let d = metrics.diskStats(forMount: preset.selectedDiskMount)
            return "\(MetricsFormatter.formatBytes(d.used))/\(MetricsFormatter.formatBytes(d.total))"
        default: return nil
        }
    }

    private func barDetail(_ m: WidgetMetricOption) -> String {
        switch m {
        case .cpu: return String(format: "%.0f%%", metrics.cpuUsagePercent)
        case .ram:
            return family == .systemSmall
                ? MetricsFormatter.formatBytes(metrics.ramUsedBytes)
                : "\(MetricsFormatter.formatBytes(metrics.ramUsedBytes))/\(MetricsFormatter.formatBytes(metrics.ramTotalBytes))"
        case .disk:
            let d = metrics.diskStats(forMount: preset.selectedDiskMount)
            return family == .systemSmall
                ? "\(Int(d.percent.rounded()))%"
                : "\(MetricsFormatter.formatBytes(d.used))/\(MetricsFormatter.formatBytes(d.total))"
        default: return primaryValue(m)
        }
    }

    private func severityColor(_ percent: Double) -> Color {
        if preset.theme == .amberTerminal {
            return settings.thresholds.severity(for: percent) == .critical ? .red : Color(red: 1.0, green: 0.72, blue: 0.12)
        }
        switch settings.thresholds.severity(for: percent) {
        case .normal: return .green
        case .warning: return .orange
        case .critical: return .red
        }
    }

    private func metricColor(_ m: WidgetMetricOption) -> Color {
        if preset.theme == .amberTerminal {
            return m == .temp && (metrics.cpuTempCelsius ?? 0) >= settings.thresholds.criticalTempCelsius
                ? .red
                : Color(red: 1.0, green: 0.72, blue: 0.12)
        }
        if preset.graphicStyle == .sparklines {
            switch m {
            case .cpu: return Color(red: 0.19, green: 0.84, blue: 0.45)
            case .ram: return Color(red: 0.20, green: 0.80, blue: 0.96)
            case .disk: return .orange
            case .temp: return .orange
            case .network: return .teal
            case .load: return .purple
            case .uptime: return .secondary
            case .latency: return metrics.internetOnline == false ? .red : .green
            }
        }
        switch m {
        case .cpu: return severityColor(metrics.cpuUsagePercent)
        case .ram: return severityColor(metrics.ramUsagePercent)
        case .disk: return severityColor(metrics.diskStats(forMount: preset.selectedDiskMount).percent)
        case .temp: return (metrics.cpuTempCelsius ?? 0) >= settings.thresholds.criticalTempCelsius ? .red : .orange
        case .network: return .teal
        case .load: return .indigo
        case .uptime: return .secondary
        case .latency: return metrics.internetOnline == false ? .red : .green
        }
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
}

// MARK: - Unified Single-Server Widget Container (Small / Medium / Large)

struct SingleServerWidgetView: View {
    let entry: RackPulseEntry
    let family: WidgetFamily

    private var lang: AppLanguage { entry.settings.language }
    private var preset: WidgetPreset { entry.activePreset }

    var body: some View {
        if let server = entry.primaryServer, let metrics = entry.primaryMetrics {
            let hist = entry.historyByID[server.id] ?? []
            let controls = PowerControlsBar(server: server, armState: entry.armState, preset: preset, lang: lang, compact: false)
            let showsBottom = family != .systemSmall && controls.showsBottomBar
            let expandedLayout = !showsBottom

            VStack(alignment: .leading, spacing: family == .systemLarge ? 8 : 4) {
                // Header
                HStack(spacing: 5) {
                    Circle()
                        .fill(metrics.isOnline ? Color.green : Color.red)
                        .frame(width: family == .systemSmall ? 7 : 8, height: family == .systemSmall ? 7 : 8)

                    if entry.servers.count > 1 {
                        Button(intent: ToggleServerPickerIntent(open: true)) {
                            HStack(spacing: 3) {
                                Text(server.name)
                                    .font((family == .systemSmall ? Font.caption : Font.subheadline).weight(.bold))
                                    .lineLimit(1)
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                    } else {
                        Text(server.name)
                            .font((family == .systemSmall ? Font.caption : Font.subheadline).weight(.bold))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 2)

                    if (preset.showPingButton || preset.shows(.latency)),
                       (metrics.latencyMs != nil || metrics.internetLatencyMs != nil) {
                        HStack(spacing: 3) {
                            if preset.pingDisplayMode != .server, let netOK = metrics.internetOnline {
                                Image(systemName: netOK ? "globe" : "wifi.slash")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundStyle(netOK ? .green : .red)
                            }
                            Text(pingBadgeText(metrics: metrics, mode: preset.pingDisplayMode, isSmall: family == .systemSmall))
                        }
                        .font(.system(size: 9, weight: .semibold).monospacedDigit())
                        .foregroundStyle(metrics.internetOnline == false && preset.pingDisplayMode != .server ? .red : .secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.primary.opacity(0.06), in: Capsule())
                    }

                    CornerSingleActionButton(
                        server: server,
                        armState: entry.armState,
                        preset: preset,
                        maxButtons: family == .systemSmall ? 2 : 4
                    )
                }

                if let armed = entry.armState, armed.serverID == server.id, !armed.isExpired() {
                    // Dedicated zero-overflow Confirmation View (works in Small, Medium, AND Large!)
                    VStack(spacing: family == .systemSmall ? 8 : 10) {
                        Spacer(minLength: 0)
                        Image(systemName: armed.action == .shutdown ? "power.circle.fill" : "arrow.clockwise.circle.fill")
                            .font(.system(size: family == .systemSmall ? 24 : 28))
                            .foregroundStyle(armed.action == .shutdown ? .red : .orange)
                        Text(L10n.confirm(armed.action, lang: lang))
                            .font((family == .systemSmall ? Font.caption : Font.subheadline).weight(.bold))
                            .multilineTextAlignment(.center)
                        HStack(spacing: 8) {
                            Button(intent: PowerActionIntent(serverID: server.id, action: armed.action)) {
                                Text(L10n.t(.confirmAction, lang: lang))
                                    .font(.caption2.weight(.bold))
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(armed.action == .shutdown ? .red : .orange)
                            .controlSize(.small)

                            Button(intent: CancelPowerArmIntent()) {
                                Image(systemName: "xmark")
                                    .font(.caption2.weight(.bold))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if metrics.isOnline {
                    DynamicWidgetBodyView(
                        metrics: metrics,
                        history: hist,
                        preset: preset,
                        settings: entry.settings,
                        family: family,
                        expandedLayout: expandedLayout
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    .clipped()
                } else {
                    // Full-widget Offline + Wake-on-LAN card
                    VStack(spacing: 8) {
                        Spacer(minLength: 0)
                        if let mac = server.macAddress, !mac.isEmpty {
                            Button(intent: WakeServerIntent(serverID: server.id)) {
                                VStack(spacing: 6) {
                                    Image(systemName: "bolt.circle.fill")
                                        .font(.system(size: family == .systemSmall ? 26 : 30))
                                    Text(L10n.t(.wakeServer, lang: lang))
                                        .font((family == .systemSmall ? Font.caption : Font.subheadline).weight(.bold))
                                    Text(L10n.t(.offline, lang: lang))
                                        .font(.caption2)
                                        .opacity(0.85)
                                }
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .padding(10)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.green)
                        } else {
                            Text(L10n.t(.offline, lang: lang))
                                .font(.subheadline.bold())
                                .foregroundStyle(.red)
                            Text(metrics.errorMessage ?? "")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                if showsBottom && !controls.isArmed {
                    controls
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .widgetURL(URL(string: "rackpulse://server/\(server.id.uuidString)"))
        }
    }

    private func pingBadgeText(metrics: ServerMetrics, mode: PingDisplayMode, isSmall: Bool) -> String {
        switch mode {
        case .internet:
            if metrics.internetOnline == false { return "No Net" }
            if let netMs = metrics.internetLatencyMs { return "\(netMs) ms" }
            if let ms = metrics.latencyMs { return "\(ms) ms" }
            return "—"
        case .server:
            return metrics.latencyMs.map { "\($0) ms" } ?? "—"
        case .both:
            let srv = metrics.latencyMs.map { "\($0)" } ?? "—"
            if let netMs = metrics.internetLatencyMs, metrics.internetOnline == true {
                return isSmall ? "\(netMs) ms" : "\(srv) / \(netMs) ms"
            }
            return "\(srv) ms"
        }
    }
}

// MARK: - Multi-Server Dashboard View

struct MultiServerListWidgetView: View {
    let servers: [ServerProfile]
    let metricsByID: [UUID: ServerMetrics]
    let preset: WidgetPreset
    let lang: AppLanguage
    let maxRows: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("RackPulse").font(.subheadline.weight(.bold))
                Spacer()
                let online = servers.filter { metricsByID[$0.id]?.isOnline == true }.count
                Text("\(online)/\(servers.count) \(L10n.t(.online, lang: lang))")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(online == servers.count ? .green : .orange)
                if preset.showRefreshButton {
                    Button(intent: RefreshMetricsIntent(serverID: nil)) {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption2.weight(.semibold))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                }
            }

            ForEach(Array(servers.prefix(maxRows))) { server in
                let m = metricsByID[server.id]
                HStack(spacing: 6) {
                    Circle()
                        .fill(m?.isOnline == true ? Color.green : Color.red)
                        .frame(width: 7, height: 7)
                    Text(server.name)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    Spacer()
                    if let m, m.isOnline {
                        HStack(spacing: 8) {
                            if preset.shows(.cpu) {
                                Text("C \(Int(m.cpuUsagePercent.rounded()))%")
                                    .foregroundStyle(WidgetColors.severity(m.cpuUsagePercent))
                            }
                            if preset.shows(.ram) {
                                Text("R \(Int(m.ramUsagePercent.rounded()))%")
                                    .foregroundStyle(WidgetColors.severity(m.ramUsagePercent))
                            }
                            if preset.shows(.disk) {
                                let d = m.diskStats(forMount: preset.selectedDiskMount)
                                Text("D \(Int(d.percent.rounded()))%")
                                    .foregroundStyle(WidgetColors.severity(d.percent))
                            }
                        }
                        .font(.caption2.monospacedDigit().weight(.medium))
                    } else {
                        Text(L10n.t(.offline, lang: lang).uppercased())
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.red)
                    }
                }
                .padding(.vertical, 2)
            }
            Spacer(minLength: 0)
        }
    }
}

// MARK: - In-Widget Interactive Server Picker (Select -> Confirm)

struct InWidgetServerPickerView: View {
    let entry: RackPulseEntry
    let compact: Bool

    private var lang: AppLanguage { entry.settings.language }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(L10n.t(.selectServer, lang: lang))
                    .font(compact ? .caption.weight(.bold) : .subheadline.weight(.bold))
                Spacer()
                Button(intent: ToggleServerPickerIntent(open: false)) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            let maxItems = compact ? 3 : 5
            ForEach(Array(entry.servers.prefix(maxItems))) { srv in
                let isSelected = (entry.pickerState.pendingServerID ?? entry.primaryServer?.id) == srv.id
                Button(intent: StageServerSelectionIntent(serverID: srv.id)) {
                    HStack(spacing: 6) {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .font(.caption2)
                            .foregroundStyle(isSelected ? .blue : .secondary)
                        Text(srv.name)
                            .font(.caption.weight(isSelected ? .bold : .regular))
                            .lineLimit(1)
                        Spacer()
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(isSelected ? Color.blue.opacity(0.15) : Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 0)

            HStack(spacing: 6) {
                Button(intent: ConfirmServerSelectionIntent()) {
                    Text(L10n.t(.confirmAction, lang: lang))
                        .font(.caption2.weight(.bold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.blue)
                .controlSize(.mini)

                if !compact {
                    Button(intent: ToggleServerPickerIntent(open: false)) {
                        Text(L10n.t(.cancel, lang: lang))
                            .font(.caption2)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
            }
        }
    }
}
