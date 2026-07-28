import CoreBluetooth
import Foundation

/// Reads battery levels of connected BLE peripherals via the standard GATT
/// Battery Service (0x180F / 0x2A19). system_profiler only reports battery
/// for Apple devices; third-party BLE keyboards and mice (NuPhy, Logitech, …)
/// expose theirs through GATT instead.
///
/// Requires NSBluetoothAlwaysUsageDescription in Info.plist; macOS shows a
/// one-time Bluetooth permission prompt on first use.
final class GATTBatteryReader: NSObject {
    private static let batteryService = CBUUID(string: "180F")
    private static let batteryLevel = CBUUID(string: "2A19")

    private let queue = DispatchQueue(label: "net.vaidotas.nibble.gatt")
    private lazy var central = CBCentralManager(delegate: self, queue: queue)

    // All state below is accessed only on `queue`.
    // Retained across reads so connections (and discovered services) persist,
    // making polls after the first one near-instant.
    private var peripherals: Set<CBPeripheral> = []
    private var pending: Set<CBPeripheral> = []
    private var levels: [String: Int] = [:]
    private var completion: (([String: Int]) -> Void)?
    private var waitingForPowerOn = false
    private var generation = 0

    /// Collects device name → percent for connected peripherals exposing the
    /// battery service. Calls completion exactly once, on a private queue.
    /// Returns [:] if Bluetooth is off, unauthorized, or a read is already
    /// in flight.
    func read(completion: @escaping ([String: Int]) -> Void) {
        queue.async {
            guard self.completion == nil else {
                completion([:])
                return
            }
            self.completion = completion
            self.levels = [:]
            self.generation += 1

            // Deadline so one stuck peripheral can't wedge the poll.
            let generation = self.generation
            self.queue.asyncAfter(deadline: .now() + 6) { [weak self] in
                guard let self, self.generation == generation else { return }
                self.finish()
            }

            switch self.central.state {
            case .poweredOn:
                self.startRead()
            case .unknown, .resetting:
                self.waitingForPowerOn = true  // finish via centralManagerDidUpdateState
            default:
                self.finish()
            }
        }
    }

    private func startRead() {
        let connected = central.retrieveConnectedPeripherals(withServices: [Self.batteryService])
        guard !connected.isEmpty else {
            finish()
            return
        }
        for peripheral in connected {
            peripherals.insert(peripheral)
            pending.insert(peripheral)
            peripheral.delegate = self
            if peripheral.state == .connected {
                proceed(with: peripheral)
            } else {
                central.connect(peripheral)
            }
        }
    }

    private func proceed(with peripheral: CBPeripheral) {
        if let characteristic = batteryCharacteristic(of: peripheral) {
            peripheral.readValue(for: characteristic)
        } else {
            peripheral.discoverServices([Self.batteryService])
        }
    }

    private func batteryCharacteristic(of peripheral: CBPeripheral) -> CBCharacteristic? {
        peripheral.services?
            .first { $0.uuid == Self.batteryService }?
            .characteristics?
            .first { $0.uuid == Self.batteryLevel }
    }

    private func settle(_ peripheral: CBPeripheral) {
        pending.remove(peripheral)
        if pending.isEmpty { finish() }
    }

    private func finish() {
        guard let completion else { return }
        self.completion = nil
        pending.removeAll()
        waitingForPowerOn = false
        completion(levels)
    }
}

extension GATTBatteryReader: CBCentralManagerDelegate, CBPeripheralDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard waitingForPowerOn else { return }
        waitingForPowerOn = false
        if central.state == .poweredOn {
            startRead()
        } else {
            finish()
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        proceed(with: peripheral)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        settle(peripheral)
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        settle(peripheral)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard error == nil,
              let service = peripheral.services?.first(where: { $0.uuid == Self.batteryService })
        else {
            settle(peripheral)
            return
        }
        peripheral.discoverCharacteristics([Self.batteryLevel], for: service)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard error == nil, let characteristic = batteryCharacteristic(of: peripheral) else {
            settle(peripheral)
            return
        }
        peripheral.readValue(for: characteristic)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        if let percent = characteristic.value?.first, percent <= 100 {
            levels[peripheral.name ?? ""] = Int(percent)
        }
        settle(peripheral)
    }
}
