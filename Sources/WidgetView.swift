import SwiftUI
import ServiceManagement

struct WidgetView: View {
    @ObservedObject var model: BatteryViewModel

    var body: some View {
        Group {
            let gauges = model.gauges
            if gauges.isEmpty {
                emptyState
            } else {
                HStack(spacing: 18) {
                    ForEach(gauges) { RingView(gauge: $0) }
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .contextMenu { menuContent }
    }

    private var emptyState: some View {
        HStack(spacing: 8) {
            Image(systemName: "wave.3.right.circle")
                .font(.system(size: 16))
            Text("No devices")
                .font(.system(size: 12, weight: .medium))
        }
        .foregroundStyle(.secondary)
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private var menuContent: some View {
        if let updated = model.lastUpdated {
            Text("Updated \(updated.formatted(date: .omitted, time: .shortened))")
        }
        Button("Refresh Now") { model.refresh() }
        Toggle("Open at Startup", isOn: LaunchAtLogin.binding)
        Divider()
        Button("Quit Nibble") { NSApp.terminate(nil) }
    }
}

struct RingView: View {
    let gauge: BatteryGauge

    private var color: Color {
        if gauge.percent <= 20 { return .red }
        if gauge.percent <= 50 { return .orange }
        return .green
    }

    var body: some View {
        VStack(spacing: 5) {
            ZStack {
                Circle()
                    .stroke(color.opacity(0.25), lineWidth: 4.5)
                Circle()
                    .trim(from: 0, to: CGFloat(gauge.percent) / 100)
                    .stroke(color, style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: gauge.symbol)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.primary)
            }
            .frame(width: 42, height: 42)

            Text("\(gauge.percent)%")
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .help("\(gauge.title): \(gauge.percent)%")
    }
}
