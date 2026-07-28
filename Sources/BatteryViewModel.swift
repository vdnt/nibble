import Foundation
import Combine

struct BatteryGauge: Identifiable {
    let id: String
    let symbol: String   // SF Symbol name
    let title: String
    let percent: Int
}

final class BatteryViewModel: ObservableObject {
    @Published private(set) var devices: [BluetoothDevice] = []
    @Published private(set) var lastUpdated: Date?

    private let monitor = BluetoothBatteryMonitor()
    private var timer: Timer?

    private static let pollInterval: TimeInterval = 30

    init() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            self?.refresh()
        }
    }

    func refresh() {
        monitor.refresh { [weak self] devices in
            guard let self else { return }
            self.devices = devices
            self.lastUpdated = Date()
        }
    }

    /// One ring per thing worth showing: earbuds collapse to min(left, right),
    /// the case gets its own ring, single-battery devices get one ring.
    var gauges: [BatteryGauge] {
        var out: [BatteryGauge] = []
        for device in devices {
            let levels = Dictionary(
                device.batteries.map { ($0.label, $0.percent) },
                uniquingKeysWith: { first, _ in first }
            )

            let pods = ["Left", "Right"].compactMap { levels[$0] }
            if let percent = pods.min() {
                out.append(BatteryGauge(
                    id: device.name,
                    symbol: device.symbolName,
                    title: device.name,
                    percent: percent
                ))
            } else if let main = levels[""] {
                out.append(BatteryGauge(
                    id: device.name,
                    symbol: device.symbolName,
                    title: device.name,
                    percent: main
                ))
            }
            if let casePercent = levels["Case"] {
                out.append(BatteryGauge(
                    id: device.name + ".case",
                    symbol: "airpods.chargingcase",
                    title: "\(device.name) Case",
                    percent: casePercent
                ))
            }
        }
        return out
    }
}
