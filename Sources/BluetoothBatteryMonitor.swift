import Foundation

struct BatteryReading {
    let label: String   // "Left", "Right", "Case", ""
    let percent: Int
}

struct BluetoothDevice {
    let name: String
    let minorType: String  // "Headphones", "Mouse", "Keyboard", ...
    let batteries: [BatteryReading]

    var symbolName: String {
        switch minorType {
        case "Headphones", "Headset": return "airpods"
        case "Mouse": return "magicmouse"
        case "Keyboard": return "keyboard"
        case "Gamepad": return "gamecontroller"
        case "Speaker": return "hifispeaker"
        default: return "dot.radiowaves.left.and.right"
        }
    }

    /// Lowest battery among components — what we surface in the menubar.
    var worstPercent: Int? {
        batteries.map(\.percent).min()
    }
}

final class BluetoothBatteryMonitor {
    private let queue = DispatchQueue(label: "net.vaidotas.nibble.poll", qos: .utility)
    private let gattReader = GATTBatteryReader()
    private var isPolling = false

    func refresh(completion: @escaping ([BluetoothDevice]) -> Void) {
        queue.async { [weak self] in
            guard let self, !self.isPolling else { return }
            self.isPolling = true
            defer { self.isPolling = false }

            let devices = self.poll()
            DispatchQueue.main.async { completion(devices) }
        }
    }

    private func poll() -> [BluetoothDevice] {
        // GATT read runs concurrently with system_profiler (which takes a
        // second or two); the reader times itself out, so the wait is bounded.
        let group = DispatchGroup()
        var gattLevels: [String: Int] = [:]
        group.enter()
        gattReader.read { levels in
            gattLevels = levels
            group.leave()
        }

        let devices = Self.parse(runSystemProfiler())
        _ = group.wait(timeout: .now() + 8)
        return Self.merge(devices, gattLevels: gattLevels)
    }

    /// system_profiler only reports battery for Apple devices; fill in
    /// levels for third-party BLE devices from the GATT battery service.
    static func merge(_ devices: [BluetoothDevice], gattLevels: [String: Int]) -> [BluetoothDevice] {
        let merged = devices.map { device -> BluetoothDevice in
            guard device.batteries.isEmpty, let percent = gattLevels[device.name] else {
                return device
            }
            return BluetoothDevice(
                name: device.name,
                minorType: device.minorType,
                batteries: [BatteryReading(label: "", percent: percent)]
            )
        }
        return sorted(merged)
    }

    private func runSystemProfiler() -> Data {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        process.arguments = ["SPBluetoothDataType", "-json"]

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            return Data()
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return data
    }

    static func parse(_ data: Data) -> [BluetoothDevice] {
        guard
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let sections = root["SPBluetoothDataType"] as? [[String: Any]],
            let section = sections.first,
            let connected = section["device_connected"] as? [[String: Any]]
        else { return [] }

        var devices: [BluetoothDevice] = []
        for entry in connected {
            // Each entry is { "<Device Name>": { props } }
            for (name, value) in entry {
                guard let props = value as? [String: Any] else { continue }

                var batteries: [BatteryReading] = []
                let fields: [(key: String, label: String)] = [
                    ("device_batteryLevelLeft", "Left"),
                    ("device_batteryLevelRight", "Right"),
                    ("device_batteryLevelCase", "Case"),
                    ("device_batteryLevelMain", ""),
                    ("device_batteryLevel", ""),
                ]
                for field in fields {
                    if let percent = Self.percentValue(props[field.key]) {
                        batteries.append(BatteryReading(label: field.label, percent: percent))
                    }
                }

                devices.append(BluetoothDevice(
                    name: name,
                    minorType: props["device_minorType"] as? String ?? "",
                    batteries: batteries
                ))
            }
        }
        return sorted(devices)
    }

    /// Stable order: devices with battery info first, then alphabetical.
    private static func sorted(_ devices: [BluetoothDevice]) -> [BluetoothDevice] {
        devices.sorted {
            if ($0.batteries.isEmpty) != ($1.batteries.isEmpty) {
                return $1.batteries.isEmpty
            }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    /// Values arrive as strings like "85%" or "85 %" (with a non-breaking
    /// space, depending on locale) — just pull out the digits.
    private static func percentValue(_ raw: Any?) -> Int? {
        if let s = raw as? String {
            let digits = s.filter(\.isWholeNumber)
            return digits.isEmpty ? nil : Int(digits)
        }
        if let n = raw as? Int { return n }
        return nil
    }
}
