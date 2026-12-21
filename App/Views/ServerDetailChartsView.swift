import Charts
import RackPulseCore
import SwiftUI

struct ServerChartsSection: View {
    let server: ServerProfile
    @Bindable var viewModel: ServerViewModel
    @State private var selectedWindow: HistoryWindow = .m15
    @State private var hoveredDate: Date?

    private var lang: AppLanguage { viewModel.lang }
    private var points: [HistoryPoint] { viewModel.historyByID[server.id] ?? [] }

    private var windowDuration: TimeInterval {
        switch selectedWindow {
        case .m15: return 15 * 60
        case .h1: return 60 * 60
        case .h6: return 6 * 60 * 60
        case .h24: return 24 * 60 * 60
        }
    }

    private var xDomain: ClosedRange<Date> {
        let end = max(points.last?.timestamp ?? Date(), Date())
        let start = end.addingTimeInterval(-windowDuration)
        return start...end
    }

    private var hoveredPoint: HistoryPoint? {
        guard let hoveredDate, !points.isEmpty else { return nil }
        return points.min(by: {
            abs($0.timestamp.timeIntervalSince(hoveredDate)) < abs($1.timestamp.timeIntervalSince(hoveredDate))
        })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(L10n.t(.historyCharts, lang: lang), systemImage: "chart.xyaxis.line")
                    .font(.headline)

                if let pt = hoveredPoint {
                    Text(pt.timestamp.formatted(date: .omitted, time: .standard))
                        .font(.caption.monospacedDigit().bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.accentColor.opacity(0.16), in: Capsule())
                        .foregroundStyle(Color.accentColor)
                }

                Spacer()
                Picker("", selection: $selectedWindow) {
                    ForEach(HistoryWindow.allCases) { win in
                        Text(win.rawValue).tag(win)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 230)
                .onChange(of: selectedWindow) { _, newWin in
                    Task { await viewModel.loadHistory(for: server, window: newWin) }
                }
            }

            if points.count < 2 {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Collecting telemetry samples every 15s...")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 12)
            } else {
                // Combined Hero Multi-Series Chart (CPU Cyan + RAM Purple + Disk Orange)
                combinedHeroChart

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 14)], spacing: 14) {
                    if points.contains(where: { $0.cpuTempCelsius != nil }) {
                        tempChart()
                    }
                    if points.contains(where: { $0.netRxBytesPerSec != nil }) {
                        networkChart()
                    }
                }
            }
        }
        .task(id: server.id) {
            await viewModel.loadHistory(for: server, window: selectedWindow)
        }
    }

    private var combinedHeroChart: some View {
        let activeCPU = hoveredPoint?.cpuPercent ?? points.last?.cpuPercent ?? 0
        let activeRAM = hoveredPoint?.ramPercent ?? points.last?.ramPercent ?? 0
        let activeDisk = hoveredPoint?.diskPercent ?? points.last?.diskPercent ?? 0

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 14) {
                legendDot(L10n.t(.cpu, lang: lang), String(format: "%.1f%%", activeCPU), color: .cyan)
                legendDot(L10n.t(.ram, lang: lang), String(format: "%.1f%%", activeRAM), color: .purple)
                legendDot(L10n.t(.disk, lang: lang), String(format: "%.1f%%", activeDisk), color: .orange)
                Spacer()
            }

            Chart {
                ForEach(points) { pt in
                    AreaMark(
                        x: .value("Time", pt.timestamp),
                        y: .value("CPU", pt.cpuPercent),
                        series: .value("Metric", "CPU"),
                        stacking: .unstacked
                    )
                    .foregroundStyle(LinearGradient(colors: [Color.cyan.opacity(0.24), Color.cyan.opacity(0.01)], startPoint: .top, endPoint: .bottom))
                    .interpolationMethod(.monotone)
                    LineMark(x: .value("Time", pt.timestamp), y: .value("CPU", pt.cpuPercent), series: .value("Metric", "CPU"))
                        .foregroundStyle(.cyan)
                        .lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                        .interpolationMethod(.monotone)

                    AreaMark(
                        x: .value("Time", pt.timestamp),
                        y: .value("RAM", pt.ramPercent),
                        series: .value("Metric", "RAM"),
                        stacking: .unstacked
                    )
                    .foregroundStyle(LinearGradient(colors: [Color.purple.opacity(0.14), Color.purple.opacity(0.01)], startPoint: .top, endPoint: .bottom))
                    .interpolationMethod(.monotone)
                    LineMark(x: .value("Time", pt.timestamp), y: .value("RAM", pt.ramPercent), series: .value("Metric", "RAM"))
                        .foregroundStyle(.purple)
                        .lineStyle(StrokeStyle(lineWidth: 2.0, lineCap: .round, lineJoin: .round))
                        .interpolationMethod(.monotone)

                    LineMark(x: .value("Time", pt.timestamp), y: .value("Disk", pt.diskPercent), series: .value("Metric", "Disk"))
                        .foregroundStyle(.orange)
                        .lineStyle(StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                        .interpolationMethod(.monotone)
                }

                if let pt = hoveredPoint {
                    RuleMark(x: .value("Selected", pt.timestamp))
                        .foregroundStyle(Color.white.opacity(0.35))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    PointMark(x: .value("Selected", pt.timestamp), y: .value("CPU", pt.cpuPercent))
                        .foregroundStyle(.cyan).symbolSize(36)
                    PointMark(x: .value("Selected", pt.timestamp), y: .value("RAM", pt.ramPercent))
                        .foregroundStyle(.purple).symbolSize(36)
                }
            }
            .chartXScale(domain: xDomain)
            .chartYScale(domain: 0...100)
            .chartXSelection(value: $hoveredDate)
            .chartPlotStyle { $0.clipped() }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 6)) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                        .foregroundStyle(Color.primary.opacity(0.12))
                    AxisValueLabel(format: .dateTime.hour().minute())
                        .font(.system(size: 9).monospacedDigit())
                }
            }
            .chartYAxis {
                AxisMarks(position: .trailing, values: [0, 25, 50, 75, 100]) { val in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                        .foregroundStyle(Color.primary.opacity(0.12))
                    AxisValueLabel {
                        if let n = val.as(Int.self) {
                            Text("\(n)%").font(.system(size: 9).monospacedDigit())
                        }
                    }
                }
            }
            .frame(height: 175)
        }
        .padding(14)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08), lineWidth: 1))
    }

    private func legendDot(_ title: String, _ value: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text(value).font(.caption.monospacedDigit().bold()).foregroundStyle(color)
        }
    }

    private func percentChart(
        title: String,
        color: Color,
        value: KeyPath<HistoryPoint, Double>
    ) -> some View {
        let vals = points.map { $0[keyPath: value] }
        let avgVal = vals.reduce(0, +) / Double(max(vals.count, 1))
        let maxVal = vals.max() ?? 0
        let activeVal = hoveredPoint?[keyPath: value] ?? vals.last ?? 0

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.subheadline.weight(.semibold))
                Spacer()
                Text(String(format: "avg %.0f%% · max %.0f%%", avgVal, maxVal))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                Text(String(format: "%.1f%%", activeVal))
                    .font(.subheadline.monospacedDigit().bold())
                    .foregroundStyle(color)
            }

            Chart {
                ForEach(points) { pt in
                    AreaMark(
                        x: .value("Time", pt.timestamp),
                        y: .value(title, pt[keyPath: value])
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [color.opacity(0.32), color.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .interpolationMethod(.catmullRom)

                    LineMark(
                        x: .value("Time", pt.timestamp),
                        y: .value(title, pt[keyPath: value])
                    )
                    .foregroundStyle(color)
                    .lineStyle(StrokeStyle(lineWidth: 2))
                    .interpolationMethod(.catmullRom)
                }

                if let pt = hoveredPoint {
                    RuleMark(x: .value("Selected", pt.timestamp))
                        .foregroundStyle(color.opacity(0.5))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    PointMark(
                        x: .value("Selected", pt.timestamp),
                        y: .value(title, pt[keyPath: value])
                    )
                    .foregroundStyle(color)
                    .symbolSize(42)
                }
            }
            .chartXScale(domain: xDomain)
            .chartYScale(domain: 0...100)
            .chartXSelection(value: $hoveredDate)
            .chartPlotStyle { plot in
                plot.clipped()
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                        .foregroundStyle(Color.primary.opacity(0.12))
                    AxisValueLabel(format: .dateTime.hour().minute())
                        .font(.system(size: 9).monospacedDigit())
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: [0, 50, 100]) { val in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                        .foregroundStyle(Color.primary.opacity(0.12))
                    AxisValueLabel {
                        if let n = val.as(Int.self) {
                            Text("\(n)%").font(.system(size: 9).monospacedDigit())
                        }
                    }
                }
            }
            .frame(height: 145)
        }
        .padding(12)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
    }

    private func tempChart() -> some View {
        let valid = points.filter { $0.cpuTempCelsius != nil }
        let temps = valid.compactMap(\.cpuTempCelsius)
        let minT = max((temps.min() ?? 20) - 5, 0)
        let maxT = (temps.max() ?? 70) + 5
        let activeTemp = hoveredPoint?.cpuTempCelsius ?? temps.last

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(L10n.t(.temp, lang: lang)).font(.subheadline.weight(.semibold))
                Spacer()
                if let lo = temps.min(), let hi = temps.max() {
                    Text(String(format: "min %.0f° · max %.0f°", lo, hi))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Text(activeTemp.map { String(format: "%.1f°C", $0) } ?? "—")
                    .font(.subheadline.monospacedDigit().bold())
                    .foregroundStyle(.orange)
            }

            Chart {
                ForEach(valid) { pt in
                    AreaMark(
                        x: .value("Time", pt.timestamp),
                        yStart: .value("Min", minT),
                        yEnd: .value("°C", pt.cpuTempCelsius ?? minT)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color.orange.opacity(0.26), Color.orange.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .interpolationMethod(.monotone)

                    LineMark(
                        x: .value("Time", pt.timestamp),
                        y: .value("°C", pt.cpuTempCelsius ?? minT)
                    )
                    .foregroundStyle(.orange)
                    .lineStyle(StrokeStyle(lineWidth: 2.0, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.monotone)
                }

                if let pt = hoveredPoint, let t = pt.cpuTempCelsius {
                    RuleMark(x: .value("Selected", pt.timestamp))
                        .foregroundStyle(Color.orange.opacity(0.5))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    PointMark(x: .value("Selected", pt.timestamp), y: .value("°C", t))
                        .foregroundStyle(.orange)
                        .symbolSize(42)
                }
            }
            .chartXScale(domain: xDomain)
            .chartYScale(domain: minT...maxT)
            .chartXSelection(value: $hoveredDate)
            .chartPlotStyle { plot in
                plot.clipped()
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                        .foregroundStyle(Color.primary.opacity(0.12))
                    AxisValueLabel(format: .dateTime.hour().minute())
                        .font(.system(size: 9).monospacedDigit())
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { val in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                        .foregroundStyle(Color.primary.opacity(0.12))
                    AxisValueLabel {
                        if let n = val.as(Double.self) {
                            Text("\(Int(n.rounded()))°").font(.system(size: 9).monospacedDigit())
                        }
                    }
                }
            }
            .frame(height: 145)
        }
        .padding(12)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
    }

    private func networkChart() -> some View {
        let valid = points.filter { $0.netRxBytesPerSec != nil }
        let activeRx = hoveredPoint?.netRxBytesPerSec ?? valid.last?.netRxBytesPerSec ?? 0
        let activeTx = hoveredPoint?.netTxBytesPerSec ?? valid.last?.netTxBytesPerSec ?? 0

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(L10n.t(.network, lang: lang)).font(.subheadline.weight(.semibold))
                Spacer()
                Text("↓ \(MetricsFormatter.formatRate(activeRx))")
                    .font(.caption.monospacedDigit().bold())
                    .foregroundStyle(.green)
                Text("↑ \(MetricsFormatter.formatRate(activeTx))")
                    .font(.caption.monospacedDigit().bold())
                    .foregroundStyle(.cyan)
            }

            Chart {
                ForEach(valid) { pt in
                    LineMark(
                        x: .value("Time", pt.timestamp),
                        y: .value("MB/s", Double(pt.netRxBytesPerSec ?? 0) / 1_048_576.0),
                        series: .value("Dir", "RX")
                    )
                    .foregroundStyle(.green)
                    .lineStyle(StrokeStyle(lineWidth: 2.0, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.monotone)

                    LineMark(
                        x: .value("Time", pt.timestamp),
                        y: .value("MB/s", Double(pt.netTxBytesPerSec ?? 0) / 1_048_576.0),
                        series: .value("Dir", "TX")
                    )
                    .foregroundStyle(.cyan)
                    .lineStyle(StrokeStyle(lineWidth: 2.0, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.monotone)
                }

                if let pt = hoveredPoint {
                    RuleMark(x: .value("Selected", pt.timestamp))
                        .foregroundStyle(Color.teal.opacity(0.5))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                }
            }
            .chartXScale(domain: xDomain)
            .chartXSelection(value: $hoveredDate)
            .chartPlotStyle { plot in
                plot.clipped()
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                        .foregroundStyle(Color.primary.opacity(0.12))
                    AxisValueLabel(format: .dateTime.hour().minute())
                        .font(.system(size: 9).monospacedDigit())
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { val in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                        .foregroundStyle(Color.primary.opacity(0.12))
                    AxisValueLabel {
                        if let n = val.as(Double.self) {
                            Text(String(format: "%.1fM", n)).font(.system(size: 9).monospacedDigit())
                        }
                    }
                }
            }
            .frame(height: 145)
        }
        .padding(12)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
    }
}
