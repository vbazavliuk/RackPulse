#if os(macOS)
import AppKit
import RackPulseCore
import SwiftUI

struct MenuBarContentView: View {
    @Bindable var viewModel: ServerViewModel
    let openMainWindow: () -> Void
    let openSettings: () -> Void

    @State private var armedAction: PowerAction?

    private var lang: AppLanguage { viewModel.lang }
    private var settings: AppSettings { viewModel.settings }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let server = viewModel.activeServer {
                let metrics = viewModel.metricsByID[server.id]

                // Header (with server switcher if multiple servers)
                HStack(spacing: 6) {
                    Circle()
                        .fill(metrics?.isOnline == true ? Color.green : Color.red)
                        .frame(width: 8, height: 8)

                    if viewModel.servers.count > 1 {
                        Menu {
                            ForEach(viewModel.servers) { srv in
                                Button(srv.name) {
                                    viewModel.selectedServerID = srv.id
                                    armedAction = nil
                                }
                            }
                        } label: {
                            HStack(spacing: 3) {
                                Text(server.name).font(.headline)
                                Image(systemName: "chevron.down").font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                    } else {
                        Text(server.name).font(.headline)
                    }

                    Spacer()

                    if let up = metrics?.uptimeSeconds {
                        Text(MetricsFormatter.formatUptime(up))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }

                    if settings.showRefreshButton {
                        Button {
                            Task { await viewModel.refreshAll() }
                        } label: {
                            if viewModel.isRefreshing {
                                ProgressView().controlSize(.mini)
                            } else {
                                Image(systemName: "arrow.clockwise")
                                    .font(.caption.weight(.semibold))
                            }
                        }
                        .buttonStyle(.borderless)
                    }
                }

                // Widget-style Telemetry Body
                if let m = metrics, m.isOnline {
                    let disk = m.diskStats(forMount: settings.selectedDiskMount)

                    if settings.graphicStyle == .gauges {
                        HStack(spacing: 10) {
                            if settings.shows(.cpu) {
                                miniRing(L10n.t(.cpu, lang: lang), m.cpuUsagePercent, m.cpuTempCelsius.map { "\(Int($0.rounded()))°C" })
                            }
                            if settings.shows(.ram) {
                                miniRing(L10n.t(.ram, lang: lang), m.ramUsagePercent, MetricsFormatter.formatBytes(m.ramUsedBytes))
                            }
                            if settings.shows(.disk) {
                                miniRing(disk.mountLabel ?? L10n.t(.disk, lang: lang), disk.percent, MetricsFormatter.formatBytes(disk.used))
                            }
                        }
                    } else {
                        VStack(spacing: 7) {
                            if settings.shows(.cpu) {
                                miniBar(
                                    L10n.t(.cpu, lang: lang),
                                    m.cpuUsagePercent,
                                    (settings.shows(.temp) && m.cpuTempCelsius != nil)
                                        ? String(format: "%.1f%% · %.0f°C", m.cpuUsagePercent, m.cpuTempCelsius!)
                                        : String(format: "%.1f%%", m.cpuUsagePercent)
                                )
                            }
                            if settings.shows(.ram) {
                                miniBar(
                                    L10n.t(.ram, lang: lang),
                                    m.ramUsagePercent,
                                    "\(MetricsFormatter.formatBytes(m.ramUsedBytes)) / \(MetricsFormatter.formatBytes(m.ramTotalBytes))"
                                )
                            }
                            if settings.shows(.disk) {
                                miniBar(
                                    disk.mountLabel.map { "\(L10n.t(.disk, lang: lang)) \($0)" } ?? L10n.t(.disk, lang: lang),
                                    disk.percent,
                                    "\(MetricsFormatter.formatBytes(disk.used)) / \(MetricsFormatter.formatBytes(disk.total))"
                                )
                            }
                        }
                    }

                    // Secondary strip (Network + Load)
                    if (settings.shows(.network) && m.netRxBytesPerSec != nil) || (settings.shows(.load) && m.loadAverage != nil) {
                        HStack {
                            if settings.shows(.network), let rx = m.netRxBytesPerSec, let tx = m.netTxBytesPerSec {
                                Text("↓ \(MetricsFormatter.formatRate(rx))  ↑ \(MetricsFormatter.formatRate(tx))")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if settings.shows(.load), let load = m.loadAverage {
                                Text(load.formatted)
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } else {
                    Text(metrics?.errorMessage ?? L10n.t(.offline, lang: lang))
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                // Inline 2-step Power Buttons (if enabled)
                if server.canTriggerPower && (settings.showRebootButton || settings.showShutdownButton) {
                    if let armed = armedAction {
                        HStack(spacing: 8) {
                            Button {
                                armedAction = nil
                                Task { await viewModel.executePower(armed, on: server) }
                            } label: {
                                Label(L10n.confirm(armed, lang: lang), systemImage: "exclamationmark.triangle.fill")
                                    .font(.caption.bold())
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(armed == .shutdown ? .red : .orange)
                            .controlSize(.small)

                            Button(L10n.t(.cancel, lang: lang)) {
                                armedAction = nil
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    } else {
                        HStack(spacing: 8) {
                            Spacer(minLength: 0)
                            if settings.showRebootButton {
                                Button {
                                    armedAction = .reboot
                                } label: {
                                    Label(L10n.t(.reboot, lang: lang), systemImage: "arrow.triangle.2.circlepath")
                                        .font(.caption.weight(.semibold))
                                }
                                .buttonStyle(.bordered)
                                .tint(.orange)
                                .controlSize(.small)
                            }
                            if settings.showShutdownButton {
                                Button {
                                    armedAction = .shutdown
                                } label: {
                                    Label(L10n.t(.shutdown, lang: lang), systemImage: "power")
                                        .font(.caption.weight(.semibold))
                                }
                                .buttonStyle(.bordered)
                                .tint(.red)
                                .controlSize(.small)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
            } else {
                Text(L10n.t(.noServers, lang: lang))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            }

            Divider()

            // Footer: Open Main App + Settings
            HStack(spacing: 8) {
                Button {
                    openMainWindow()
                } label: {
                    Label(L10n.t(.openApp, lang: lang), systemImage: "macwindow")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

                Button {
                    openSettings()
                } label: {
                    Image(systemName: "gearshape")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help(L10n.t(.settings, lang: lang))
            }
        }
        .padding(14)
        .frame(width: 310)
        .task {
            await viewModel.refreshAll()
        }
    }

    private func miniBar(_ label: String, _ pct: Double, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(label).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                Text(detail).font(.caption2.monospacedDigit().weight(.medium))
            }
            ProgressView(value: min(max(pct, 0), 100), total: 100)
                .tint(severityColor(pct))
        }
    }

    private func miniRing(_ label: String, _ pct: Double, _ sub: String?) -> some View {
        VStack(spacing: 3) {
            ZStack {
                Circle().stroke(Color.primary.opacity(0.12), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: CGFloat(min(max(pct, 0), 100) / 100))
                    .stroke(severityColor(pct), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(Int(pct.rounded()))%")
                    .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
            }
            .frame(width: 48, height: 48)
            Text(label).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            if let sub {
                Text(sub).font(.system(size: 9).monospacedDigit()).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func severityColor(_ percent: Double) -> Color {
        switch MetricSeverity.from(percent: percent) {
        case .normal: return .green
        case .warning: return .orange
        case .critical: return .red
        }
    }
}
#endif
