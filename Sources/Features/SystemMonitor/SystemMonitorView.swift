import SwiftUI

struct SystemMonitorView: View {
    static let cornerRadius: CGFloat = 16
    @ObservedObject var viewModel: SystemMonitorViewModel

    let openCachesAction: () -> Void
    var arrowCenterX: CGFloat?

    var body: some View {
        let snapshot = viewModel.snapshot
        let panelShape = RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
        let fill = Color(nsColor: .windowBackgroundColor)
        let border = Color(nsColor: .separatorColor)

        VStack(alignment: .leading, spacing: 14) {
            header
            metricGrid(snapshot: snapshot)
            Divider()
            footer
        }
        .padding(20)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
        .background {
            panelShape.fill(fill)
                .overlay { panelShape.strokeBorder(border, lineWidth: 1) }
                .padding(.top, arrowCenterX == nil ? 0 : CalendarPopoverMetrics.arrowHeight - CalendarPopoverMetrics.arrowBodyOverlap)
        }
        .overlay(alignment: .topLeading) {
            if let arrowCenterX {
                CalendarPopoverArrowShape().fill(fill)
                    .overlay { CalendarPopoverArrowStrokeShape().stroke(border, lineWidth: 1) }
                    .frame(width: CalendarPopoverMetrics.arrowWidth, height: CalendarPopoverMetrics.arrowHeight)
                    .offset(x: arrowCenterX - CalendarPopoverMetrics.arrowWidth / 2)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }

    private var header: some View {
        HStack {
            Text("系统监控")
                .font(.system(size: 22, weight: .semibold))
                .accessibilityAddTraits(.isHeader)

            Spacer()

            Button {
                viewModel.refresh()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("刷新")
            .accessibilityLabel("刷新系统状态")
        }
    }

    private func metricGrid(snapshot: SystemMonitorSnapshot) -> some View {
        LazyVGrid(
            columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())],
            spacing: 12
        ) {
            MetricCard(
                title: "处理器",
                value: snapshot.cpuUsage.map(percentage) ?? "—",
                detail: "当前总占用",
                systemImage: "cpu",
                tint: .blue,
                progress: snapshot.cpuUsage
            )
            MetricCard(
                title: "内存",
                value: percentage(snapshot.memoryUsage),
                detail: "\(bytes(snapshot.usedMemory)) / \(bytes(snapshot.totalMemory))",
                systemImage: "memorychip",
                tint: .purple,
                progress: snapshot.memoryUsage
            )
            MetricCard(
                title: "磁盘",
                value: percentage(ratio(used: snapshot.usedDisk, total: snapshot.totalDisk)),
                detail: "\(bytes(snapshot.usedDisk)) / \(bytes(snapshot.totalDisk))",
                systemImage: "internaldrive",
                tint: .orange,
                progress: ratio(used: snapshot.usedDisk, total: snapshot.totalDisk)
            )
            MetricCard(
                title: "运行时间",
                value: duration(snapshot.uptime),
                detail: "系统已连续运行",
                systemImage: "clock",
                tint: .green,
                progress: nil
            )
        }
    }

    private var footer: some View {
        HStack {
            Label("数据每 2 秒刷新", systemImage: "waveform.path.ecg")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)

            Spacer()

            Button {
                openCachesAction()
            } label: {
                Label("在 Finder 中查看缓存", systemImage: "folder")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }

    private func percentage(_ value: Double) -> String {
        "\(Int((value * 100).rounded()))%"
    }

    private func ratio(used: UInt64, total: UInt64) -> Double {
        total > 0 ? min(Double(used) / Double(total), 1) : 0
    }

    private func bytes(_ value: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(value), countStyle: .binary)
    }

    private func duration(_ value: TimeInterval) -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = value >= 86_400 ? [.day, .hour] : [.hour, .minute]
        formatter.unitsStyle = .abbreviated
        return formatter.string(from: value) ?? "--"
    }
}

private struct MetricCard: View {
    let title: String
    let value: String
    let detail: String
    let systemImage: String
    let tint: Color
    let progress: Double?

    var body: some View {
        let cardShape = RoundedRectangle(cornerRadius: 12, style: .continuous)

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 25, height: 25)
                    .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 7))
                    .accessibilityHidden(true)

                Text(title)
                    .font(.system(size: 13, weight: .medium))
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(value)
                    .font(.system(size: 28, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            GeometryReader { geometry in
                if let progress {
                    Capsule()
                        .fill(tint.opacity(0.14))
                        .overlay(alignment: .leading) {
                            Capsule()
                                .fill(tint)
                                .frame(width: geometry.size.width * min(max(progress, 0), 1))
                        }
                }
            }
            .frame(height: 5)
            .accessibilityHidden(true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 136, alignment: .topLeading)
        .background(Color(nsColor: .controlBackgroundColor), in: cardShape)
        .overlay {
            cardShape.strokeBorder(Color(nsColor: .separatorColor).opacity(0.55), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }
}
