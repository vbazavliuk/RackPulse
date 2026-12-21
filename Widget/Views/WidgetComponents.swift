import RackPulseCore
import SwiftUI
import WidgetKit

enum WidgetColors {
    static func severity(_ percent: Double) -> Color {
        switch MetricSeverity.from(percent: percent) {
        case .normal: return .green
        case .warning: return .orange
        case .critical: return .red
        }
    }
}

struct MetricBarRow: View {
    let label: String
    let percent: Double
    let detail: String
    let compact: Bool
    var tintColor: Color? = nil

    var body: some View {
        let fill = tintColor ?? WidgetColors.severity(percent)
        VStack(alignment: .leading, spacing: compact ? 2 : 3) {
            HStack {
                Text(label)
                    .font(compact ? .caption2.weight(.semibold) : .caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 4)
                Text(detail)
                    .font((compact ? Font.caption2 : Font.caption).monospacedDigit().weight(.medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.12))
                    Capsule()
                        .fill(fill)
                        .frame(width: max(6, geo.size.width * CGFloat(min(max(percent, 0), 100) / 100)))
                        .widgetAccentable()
                }
            }
            .frame(height: compact ? 5 : 6)
        }
    }
}

struct MetricRingView: View {
    let label: String
    let percent: Double
    let subtitle: String?
    let size: CGFloat
    var tintColor: Color? = nil

    var body: some View {
        let lineW: CGFloat = size > 52 ? 5.5 : 4.0
        let fill = tintColor ?? WidgetColors.severity(percent)
        VStack(spacing: 2) {
            ZStack {
                Circle()
                    .inset(by: lineW / 2)
                    .stroke(Color.primary.opacity(0.12), lineWidth: lineW)
                Circle()
                    .inset(by: lineW / 2)
                    .trim(from: 0, to: CGFloat(min(max(percent, 0), 100) / 100))
                    .stroke(
                        fill,
                        style: StrokeStyle(lineWidth: lineW, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .widgetAccentable()
                Text("\(Int(percent.rounded()))%")
                    .font(.system(size: size > 50 ? 11 : (size >= 38 ? 10 : 8.5), weight: .bold, design: .rounded).monospacedDigit())
            }
            .frame(width: size, height: size)

            Text(label)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.system(size: 8.5).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

struct ConcentricRingsWidgetView: View {
    let items: [(label: String, percent: Double, color: Color)]
    let diameter: CGFloat

    var body: some View {
        let ringWidth: CGFloat = diameter > 110 ? 7.5 : 6.0
        let ringGap: CGFloat = 2.5

        ZStack {
            ForEach(Array(items.prefix(3).enumerated()), id: \.offset) { idx, item in
                let inset = CGFloat(idx) * (ringWidth + ringGap) + ringWidth / 2
                Circle()
                    .inset(by: inset)
                    .stroke(item.color.opacity(0.18), lineWidth: ringWidth)
                Circle()
                    .inset(by: inset)
                    .trim(from: 0, to: CGFloat(min(max(item.percent, 0), 100) / 100))
                    .stroke(item.color, style: StrokeStyle(lineWidth: ringWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .widgetAccentable()
            }

            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(items.prefix(3).enumerated()), id: \.offset) { _, item in
                    HStack(spacing: 3) {
                        Circle().fill(item.color).frame(width: 4.5, height: 4.5)
                        Text("\(item.label) \(Int(item.percent.rounded()))%")
                            .font(.system(size: 8, weight: .bold, design: .rounded).monospacedDigit())
                            .lineLimit(1)
                    }
                }
            }
        }
        .frame(width: diameter, height: diameter)
        .frame(maxWidth: .infinity)
    }
}

struct MiniSparklineView: View {
    let values: [Double]
    let color: Color

    var body: some View {
        GeometryReader { geo in
            if values.count >= 2 {
                let minV = max((values.min() ?? 0) * 0.85, 0)
                let maxV = max((values.max() ?? 100) * 1.1, minV + 10)
                let range = max(maxV - minV, 1)
                let padY: CGFloat = 2
                let usableH = max(geo.size.height - padY * 2, 2)
                let stepX = geo.size.width / CGFloat(values.count - 1)

                let pts: [CGPoint] = values.enumerated().map { idx, val in
                    let x = CGFloat(idx) * stepX
                    let norm = min(max((val - minV) / range, 0), 1)
                    let y = padY + usableH * (1 - CGFloat(norm))
                    return CGPoint(x: x, y: y)
                }

                // Smooth horizontal-tangent Bezier curve (monotone-like, never overshoots or jags)
                let linePath = Path { path in
                    path.move(to: pts[0])
                    for i in 1..<pts.count {
                        let prev = pts[i - 1]
                        let curr = pts[i]
                        let midX = (prev.x + curr.x) / 2
                        path.addCurve(
                            to: curr,
                            control1: CGPoint(x: midX, y: prev.y),
                            control2: CGPoint(x: midX, y: curr.y)
                        )
                    }
                }

                let areaPath = Path { path in
                    path.addPath(linePath)
                    path.addLine(to: CGPoint(x: geo.size.width, y: geo.size.height))
                    path.addLine(to: CGPoint(x: 0, y: geo.size.height))
                    path.closeSubpath()
                }

                ZStack {
                    areaPath
                        .fill(
                            LinearGradient(
                                colors: [color.opacity(0.30), color.opacity(0.02)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    linePath
                        .stroke(color, style: StrokeStyle(lineWidth: 2.0, lineCap: .round, lineJoin: .round))
                        .widgetAccentable()
                }
                .clipped()
            } else {
                Capsule().fill(color.opacity(0.25)).frame(height: 3)
                    .frame(maxHeight: .infinity, alignment: .center)
            }
        }
    }
}

struct PowerControlsBar: View {
    let server: ServerProfile
    let armState: PowerArmState?
    let preset: WidgetPreset
    let lang: AppLanguage
    let compact: Bool

    var activeButtonCount: Int {
        var count = 0
        if preset.showRefreshButton { count += 1 }
        if preset.showPingButton { count += 1 }
        if server.canTriggerPower && preset.showRebootButton { count += 1 }
        if server.canTriggerPower && preset.showShutdownButton { count += 1 }
        return count
    }

    var isArmed: Bool {
        if let armed = armState, armed.serverID == server.id, !armed.isExpired() {
            return true
        }
        return false
    }

    /// Bottom bar is shown when armed OR when 2+ buttons are enabled and `compactCornerButtons` is OFF.
    var showsBottomBar: Bool {
        if isArmed { return true }
        if preset.compactCornerButtons { return false }
        return activeButtonCount >= 2
    }

    var body: some View {
        if let armed = armState, armed.serverID == server.id, !armed.isExpired() {
            HStack(spacing: 6) {
                Button(intent: PowerActionIntent(serverID: server.id, action: armed.action)) {
                    Label(L10n.confirm(armed.action, lang: lang), systemImage: "exclamationmark.triangle.fill")
                        .font(.caption2.weight(.bold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(armed.action == .shutdown ? .red : .orange)
                .controlSize(.mini)

                Button(intent: CancelPowerArmIntent()) {
                    Image(systemName: "xmark")
                        .font(.caption2.weight(.bold))
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }
        } else if !preset.compactCornerButtons && activeButtonCount >= 2 {
            HStack(spacing: 6) {
                if preset.showRefreshButton {
                    Button(intent: RefreshMetricsIntent(serverID: server.id.uuidString)) {
                        actionLabel(title: L10n.t(.refresh, lang: lang), systemImage: "arrow.clockwise")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(.blue)
                    .controlSize(.mini)
                }

                if preset.showPingButton {
                    Button(intent: PingTestIntent(serverID: server.id)) {
                        actionLabel(title: L10n.t(.pingTest, lang: lang), systemImage: "antenna.radiowaves.left.and.right")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(.teal)
                    .controlSize(.mini)
                }

                if server.canTriggerPower {
                    if preset.showRebootButton {
                        powerButton(.reboot, tint: .orange)
                    }
                    if preset.showShutdownButton {
                        powerButton(.shutdown, tint: .red)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func actionLabel(title: String, systemImage: String) -> some View {
        if compact {
            Image(systemName: systemImage)
                .font(.caption2.weight(.semibold))
        } else {
            Label(title, systemImage: systemImage)
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    @ViewBuilder
    private func powerButton(_ action: PowerAction, tint: Color) -> some View {
        let icon = action == .reboot ? "arrow.triangle.2.circlepath" : "power"
        let title = action == .reboot ? L10n.t(.reboot, lang: lang) : L10n.t(.shutdown, lang: lang)
        if server.powerPolicy == .biometricApp,
           let url = URL(string: "rackpulse://power-confirm/\(server.id.uuidString)/\(action.rawValue)") {
            Link(destination: url) {
                actionLabel(title: title, systemImage: icon)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 6))
                    .foregroundStyle(tint)
            }
        } else {
            Button(intent: PowerActionIntent(serverID: server.id, action: action)) {
                actionLabel(title: title, systemImage: icon)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(tint)
            .controlSize(.mini)
        }
    }
}

/// Compact circular corner buttons shown in the widget header when 1 button is enabled OR compactCornerButtons is ON.
struct CornerSingleActionButton: View {
    let server: ServerProfile
    let armState: PowerArmState?
    let preset: WidgetPreset
    let maxButtons: Int

    private var activeCount: Int {
        var c = 0
        if preset.showRefreshButton { c += 1 }
        if preset.showPingButton { c += 1 }
        if server.canTriggerPower && preset.showRebootButton { c += 1 }
        if server.canTriggerPower && preset.showShutdownButton { c += 1 }
        return c
    }

    private var isArmed: Bool {
        if let armed = armState, armed.serverID == server.id, !armed.isExpired() { return true }
        return false
    }

    var body: some View {
        let showInCorner = !isArmed && (activeCount == 1 || (preset.compactCornerButtons && activeCount > 0))
        if showInCorner {
            HStack(spacing: 4) {
                if preset.showRefreshButton {
                    Button(intent: RefreshMetricsIntent(serverID: server.id.uuidString)) {
                        circleIcon("arrow.clockwise", tint: .blue)
                    }
                    .buttonStyle(.plain)
                }
                if preset.showPingButton && maxButtons > 1 {
                    Button(intent: PingTestIntent(serverID: server.id)) {
                        circleIcon("antenna.radiowaves.left.and.right", tint: .teal)
                    }
                    .buttonStyle(.plain)
                } else if preset.showPingButton && !preset.showRefreshButton {
                    Button(intent: PingTestIntent(serverID: server.id)) {
                        circleIcon("antenna.radiowaves.left.and.right", tint: .teal)
                    }
                    .buttonStyle(.plain)
                }
                if server.canTriggerPower && preset.showRebootButton && (maxButtons > 1 || (!preset.showRefreshButton && !preset.showPingButton)) {
                    cornerPowerButton(.reboot, icon: "arrow.triangle.2.circlepath", tint: .orange)
                }
                if server.canTriggerPower && preset.showShutdownButton && (maxButtons > 1 || (!preset.showRefreshButton && !preset.showPingButton && !preset.showRebootButton)) {
                    cornerPowerButton(.shutdown, icon: "power", tint: .red)
                }
            }
        }
    }

    @ViewBuilder
    private func cornerPowerButton(_ action: PowerAction, icon: String, tint: Color) -> some View {
        if server.powerPolicy == .biometricApp,
           let url = URL(string: "rackpulse://power-confirm/\(server.id.uuidString)/\(action.rawValue)") {
            Link(destination: url) {
                circleIcon(icon, tint: tint)
            }
        } else {
            Button(intent: PowerActionIntent(serverID: server.id, action: action)) {
                circleIcon(icon, tint: tint)
            }
            .buttonStyle(.plain)
        }
    }

    private func circleIcon(_ systemName: String, tint: Color) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(tint)
            .frame(width: 22, height: 22)
            .background(tint.opacity(0.16), in: Circle())
    }
}
