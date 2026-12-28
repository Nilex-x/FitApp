import CoreBluetooth
import FitCore
import Foundation
import Observation

/// Cœur en direct par le service Bluetooth standard 0x180D.
/// Indicatif seulement : ne pilote jamais le chrono.
@MainActor @Observable
final class HeartRateMonitor: NSObject {
    static let shared = HeartRateMonitor()

    enum State: Equatable {
        case idle, searching, connecting, connected, unavailable(String)
    }

    private(set) var state = State.idle
    private(set) var devices: [CBPeripheral] = []
    private(set) var bpm: Int?
    private(set) var receivedAt = Date.distantPast

    private static let service = CBUUID(string: "180D")
    private static let measurement = CBUUID(string: "2A37")
    private static let savedKey = "heartRatePeripheral"

    private var central: CBCentralManager?
    private var peripheral: CBPeripheral?
    private var failures = 0

    var hasSavedDevice: Bool { UserDefaults.standard.string(forKey: Self.savedKey) != nil }

    /// Valeur récente, sinon nil : on n'affiche pas un chiffre figé.
    func current(at now: Date) -> Int? { now.timeIntervalSince(receivedAt) < 10 ? bpm : nil }

    /// Créer le gestionnaire déclenche la demande d'autorisation : seulement à la demande,
    /// ou pour reprendre un appareil déjà choisi.
    func start() {
        if let central {
            if central.state == .poweredOn { resume(central) }
        } else {
            central = CBCentralManager(delegate: self, queue: .main)
        }
    }

    func connect(_ device: CBPeripheral) {
        guard let central else { return }
        central.stopScan()
        peripheral = device
        device.delegate = self
        state = .connecting
        // Sans délai d'expiration : la connexion aboutit dès que l'appareil réapparaît.
        central.connect(device)
    }

    func forget() {
        UserDefaults.standard.removeObject(forKey: Self.savedKey)
        if let peripheral { central?.cancelPeripheralConnection(peripheral) }
        peripheral = nil
        bpm = nil
        state = .idle
        devices = []
    }

    private func resume(_ central: CBCentralManager) {
        if let peripheral {
            if peripheral.state == .disconnected { connect(peripheral) }
            return
        }
        if let saved = UserDefaults.standard.string(forKey: Self.savedKey).flatMap(UUID.init),
           let known = central.retrievePeripherals(withIdentifiers: [saved]).first {
            connect(known)
            return
        }
        devices = central.retrieveConnectedPeripherals(withServices: [Self.service])
        state = .searching
        central.scanForPeripherals(withServices: [Self.service])
    }
}

// Les délégués sont appelés sur la file principale (voir `queue: .main`).
extension HeartRateMonitor: @preconcurrency CBCentralManagerDelegate, @preconcurrency CBPeripheralDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn: resume(central)
        case .poweredOff: state = .unavailable("Bluetooth désactivé.")
        case .unauthorized: state = .unavailable("Autorise le Bluetooth pour FitApp dans Réglages.")
        case .unsupported: state = .unavailable("Bluetooth indisponible sur cet appareil.")
        default: break
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi: NSNumber) {
        if !devices.contains(peripheral) { devices.append(peripheral) }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        state = .connected
        failures = 0
        UserDefaults.standard.set(peripheral.identifier.uuidString, forKey: Self.savedKey)
        peripheral.discoverServices([Self.service])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        bpm = nil
        // Échec répété : on espace les essais (2, 4, 8… 60 s) pour épargner la batterie.
        failures += 1
        let delay = min(pow(2, Double(failures)), 60)
        let id = peripheral.identifier
        Task {
            try? await Task.sleep(for: .seconds(delay))
            if let current = self.peripheral, current.identifier == id, current.state == .disconnected {
                connect(current)
            }
        }
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        reconnect(peripheral)
    }

    private func reconnect(_ device: CBPeripheral) {
        bpm = nil
        // Après « Oublier », `peripheral` est nil : on ne reconnecte pas.
        if device == peripheral { connect(device) }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        for service in peripheral.services ?? [] where service.uuid == Self.service {
            peripheral.discoverCharacteristics([Self.measurement], for: service)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        for characteristic in service.characteristics ?? [] where characteristic.uuid == Self.measurement {
            peripheral.setNotifyValue(true, for: characteristic)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard characteristic.uuid == Self.measurement, let data = characteristic.value else { return }
        bpm = HeartRatePacket.bpm([UInt8](data))
        receivedAt = .now
    }
}
