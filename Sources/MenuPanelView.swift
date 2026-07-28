import SwiftUI

struct MenuPanelView: View {
    @ObservedObject var model: BatteryViewModel
    @ObservedObject var widget: FloatingPanelController

    private struct StatCard: Identifiable {
        let id: String
        let symbol: String
        let title: String
        let percent: Int
        let rows: [(label: String, percent: Int)]
    }

    /// One card per pane: earbuds and their case are separate cards.
    private var cards: [StatCard] {
        var out: [StatCard] = []
        for device in model.devices where !device.batteries.isEmpty {
            let levels = Dictionary(
                device.batteries.map { ($0.label, $0.percent) },
                uniquingKeysWith: { first, _ in first }
            )
            let pods = ["Left", "Right"].compactMap { label in
                levels[label].map { (label: label, percent: $0) }
            }
            if let worst = pods.map(\.percent).min() {
                out.append(StatCard(
                    id: device.name, symbol: device.symbolName,
                    title: device.name, percent: worst, rows: pods
                ))
            } else if let main = levels[""] {
                out.append(StatCard(
                    id: device.name, symbol: device.symbolName,
                    title: device.name, percent: main, rows: []
                ))
            }
            if let casePercent = levels["Case"] {
                out.append(StatCard(
                    id: device.name + ".case", symbol: "airpods.chargingcase",
                    title: "Case", percent: casePercent, rows: []
                ))
            }
        }
        return out
    }

    var body: some View {
        VStack(spacing: 10) {
            let cards = cards
            if cards.isEmpty {
                emptyCard
            } else {
                LazyVGrid(columns: columns(for: cards.count), spacing: 10) {
                    ForEach(cards) { CardView(card: $0) }
                }
            }
            footer
        }
        .padding(12)
        .frame(width: 340)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(.sRGB, white: 0.09, opacity: 1))
        )
        .preferredColorScheme(.dark)
    }

    private func columns(for count: Int) -> [GridItem] {
        Array(
            repeating: GridItem(.flexible(), spacing: 10, alignment: .top),
            count: count > 1 ? 2 : 1
        )
    }

    private var emptyCard: some View {
        HStack(spacing: 8) {
            Image(systemName: "wave.3.right.circle")
                .font(.system(size: 18))
            Text("No devices connected")
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .background(cardBackground)
    }

    private var footer: some View {
        HStack {
            if let updated = model.lastUpdated {
                Text("Updated \(updated.formatted(date: .omitted, time: .shortened))")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
            Spacer()
            Menu {
                Toggle("Show Widget", isOn: $widget.isShown)
                Picker("Widget Transparency", selection: $widget.background) {
                    ForEach(WidgetBackgroundStyle.allCases, id: \.self) { style in
                        Text(style.label).tag(style)
                    }
                }
                Button("Refresh") { model.refresh() }
                Toggle("Open at Startup", isOn: LaunchAtLogin.binding)
                Divider()
                Button("Quit") { NSApp.terminate(nil) }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 20)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .padding(.horizontal, 4)
    }

    private struct CardView: View {
        let card: StatCard

        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 7) {
                    Image(systemName: card.symbol)
                        .font(.system(size: 17, weight: .medium))
                    Text(card.title)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(.secondary)

                Text("\(card.percent)%")
                    .font(.system(size: 28, weight: .bold).monospacedDigit())

                if card.rows.isEmpty {
                    levelBar(card.percent)
                } else {
                    VStack(spacing: 4) {
                        ForEach(card.rows, id: \.label) { row in
                            HStack {
                                Text(row.label)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text("\(row.percent)%")
                                    .foregroundStyle(levelColor(row.percent))
                                    .fontWeight(.semibold)
                            }
                            .font(.system(size: 11).monospacedDigit())
                        }
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cardBackground)
        }

        private func levelBar(_ percent: Int) -> some View {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.1))
                    Capsule()
                        .fill(levelColor(percent))
                        .frame(width: geo.size.width * CGFloat(percent) / 100)
                }
            }
            .frame(height: 4)
            .padding(.top, 2)
        }

        private func levelColor(_ percent: Int) -> Color {
            if percent <= 20 { return .red }
            if percent <= 50 { return .orange }
            return .green
        }
    }
}

private let cardBackground = RoundedRectangle(cornerRadius: 12, style: .continuous)
    .fill(Color.white.opacity(0.08))
