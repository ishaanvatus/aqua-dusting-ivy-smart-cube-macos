//
//  BluetoothManager.swift
//  CubeTimerMac
//

import Foundation
import CoreBluetooth
import CryptoSwift

extension Data {
    var hexString: String {
        self.map { String(format: "%02X", $0) }.joined()
    }
}
// MARK: - BLE Constants
var cubeMAC: [UInt8] = []
let macCharacteristicUUID = CBUUID(string: "FFF1")
let cubeServiceUUID = CBUUID(string: "FFF0")
let cubeCharacteristicFFF6UUID = CBUUID(string: "FFF6")
let aesKeyData = Data([0x57,0xb1,0xf9,0xab,0xcd,0x5a,0xe8,0xa7,0x9c,0xb9,0x8c,0xe7,0x57,0x8c,0x51,0x08])

// CRC + AES functions unchanged…
func crc16Modbus(_ data: Data) -> UInt16 {
    var crc: UInt16 = 0xFFFF
    for byte in data {
        crc ^= UInt16(byte)
        for _ in 0..<8 {
            crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xA001 : crc >> 1
        }
    }
    return crc
}

func aesEncryptECB(input: Data, key: Data) -> Data? {
    do {
        let aes = try AES(key: Array(key), blockMode: ECB(), padding: .zeroPadding)
        return Data(try aes.encrypt(Array(input)))
    } catch {
        print("AES encrypt error: \(error)")
        return nil
    }
}

func aesDecryptECB(input: Data, key: Data) -> Data? {
    do {
        let aes = try AES(key: Array(key), blockMode: ECB(), padding: .zeroPadding)
        return Data(try aes.decrypt(Array(input)))
    } catch {
        print("AES decrypt error: \(error)")
        return nil
    }
}
class BluetoothManager: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {

    var centralManager: CBCentralManager!
    var cubePeripheral: CBPeripheral?
    var fff6Characteristic: CBCharacteristic?
    
    var shouldScan = false
    var onConnectionSuccess: (() -> Void)?

    override init() {
        super.init()
        centralManager = CBCentralManager(delegate: self, queue: nil)
    }

    func startConnection() {
        guard centralManager.state == .poweredOn else {
            print("Bluetooth not ready")
            return
        }
        shouldScan = true
        centralManager.scanForPeripherals(withServices: nil)
        print("Scanning for cube…")
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .poweredOn, shouldScan {
            centralManager.scanForPeripherals(withServices: nil)
        }
    }

    func centralManager(_ central: CBCentralManager,
                        didDiscover peripheral: CBPeripheral,
                        advertisementData: [String : Any],
                        rssi RSSI: NSNumber) {
        
        let cleanName = (peripheral.name ?? "").trimmingCharacters(in: .whitespaces)
        if cleanName == "QY-QYSC-S-A196" {
            print("Found cube")
            cubePeripheral = peripheral
            centralManager.stopScan()
            centralManager.connect(peripheral)
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        print("Connected to cube!")
        onConnectionSuccess?()
        peripheral.delegate = self
        peripheral.discoverServices([cubeServiceUUID])
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let services = peripheral.services else { return }
        for service in services {
            peripheral.discoverCharacteristics(nil, for: service)
        }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didDiscoverCharacteristicsFor service: CBService,
                    error: Error?) {
        
        guard let characteristics = service.characteristics else { return }
        
        for characteristic in characteristics {
            if characteristic.uuid == macCharacteristicUUID {
                peripheral.readValue(for: characteristic)
            }
            if characteristic.uuid == cubeCharacteristicFFF6UUID {
                fff6Characteristic = characteristic
                peripheral.setNotifyValue(true, for: characteristic)

                if cubeMAC.count != 6 {
                    cubeMAC = [0xCC, 0xA3, 0x00, 0x00, 0xA1, 0x96]
                }
            }
        }
    }
    func peripheral(_ peripheral: CBPeripheral,
                    didUpdateNotificationStateFor characteristic: CBCharacteristic,
                    error: Error?) {

        if characteristic.uuid == cubeCharacteristicFFF6UUID && characteristic.isNotifying {
            print("FFF6 notifications enabled — sending APP HELLO…")

            DispatchQueue.main.asyncAfter(deadline: .now()) {
                self.sendAppHello(to: peripheral)
            }
        }
    }


    func peripheral(_ peripheral: CBPeripheral,
                    didUpdateValueFor characteristic: CBCharacteristic,
                    error: Error?) {

        if characteristic.uuid == macCharacteristicUUID {
            if let data = characteristic.value, data.count >= 6 {
                cubeMAC = Array(data.prefix(6))
                print("Cube MAC:", cubeMAC)
            }
            return
        }

        if let encrypted = characteristic.value {
            handleCubeData(encrypted)
        }
    }
    func handleCubeData(_ encrypted: Data) {
        guard let decrypted = aesDecryptECB(input: encrypted, key: aesKeyData),
              decrypted.count >= 38 else {
            print("Invalid decrypted packet length")
            return
        }

        let opcode = decrypted[2]
        switch opcode {
        case 0x02: // Cube Hello
            handleCubeHello(decrypted)
            sendACK(for: decrypted)
        case 0x03: // State Change
            handleStateChange(decrypted)
        default:
            print("Unknown opcode:", opcode)
        }
    }

    func handleCubeHello(_ data: Data) {
        let ts = data[3..<7].reduce(0) { ($0 << 8) | UInt32($1) }
        let cubeStateData = data[7..<34]
        guard let cubeState = parseCubeSubstate(from: Data(cubeStateData)) else { return }
        let battery = data[35]

        print("Cube Hello: battery=\(battery), timestamp=\(ts)")

        NotificationCenter.default.post(
            name: .didUpdateCubeState,
            object: ["cubeState": cubeState, "move": 0, "battery": battery, "timestamp": ts]
        )
    }


    func handleStateChange(_ decrypted: Data) {
        // Extract timestamp, state, move, etc.
        let ts = decrypted[3..<7].reduce(0) { ($0 << 8) | UInt32($1) }
        let substateData = decrypted[7..<34]
        guard let cubeState = parseCubeSubstate(from: Data(substateData)) else { return }
        let moveCode = decrypted[34]
        let battery = decrypted[35]
        let needsACK = decrypted[91]

        // ✅ If Needs ACK == 1, send ACK
        if needsACK == 1 {
            sendACK(for: decrypted)
        }
        DispatchQueue.main.async {
            
            NotificationCenter.default.post(
                name: .didUpdateCubeState,
                object: ["cubeState": cubeState,
                         "move": moveCode,
                         "battery": battery,
                         "timestamp": ts] as [String : Any]
            )
        }
    }


    func parseCubeSubstate(from data: Data) -> [UInt8]? {
        guard data.count == 27 else { return nil }
        var result: [UInt8] = []
        for byte in data {
            let low = byte & 0x0F
            let high = (byte >> 4) & 0x0F
            result.append(low)
            result.append(high)
        }
        return result
    }

    func sendAppHello(to peripheral: CBPeripheral) {
        guard let characteristic = fff6Characteristic else { return }

        // Check if characteristic allows writing
        guard characteristic.properties.contains(.write) || characteristic.properties.contains(.writeWithoutResponse) else {
            print("Cannot send App Hello: FFF6 write not permitted")
            return
        }

        guard cubeMAC.count == 6 else {
            print("ERROR: Cube MAC not available!")
            return
        }

        var packet = Data()
        packet.append(0xFE)             // Header
        packet.append(0x15)             // Length
        packet.append(contentsOf: Array(repeating: 0x00, count: 11))
        packet.append(contentsOf: cubeMAC.reversed())  // MAC in reverse

        // CRC16-Modbus
        let crc = crc16Modbus(packet)
        packet.append(UInt8(crc & 0xFF))
        packet.append(UInt8((crc >> 8) & 0xFF))

        // Encrypt
        guard let encrypted = aesEncryptECB(input: packet, key: aesKeyData) else {
            print("Failed to encrypt App Hello")
            return
        }

        print("Sending ENCRYPTED App Hello:", encrypted.hexString)
        peripheral.writeValue(encrypted, for: characteristic, type: .withoutResponse)
    }

    func sendACK(for original: Data) {
        guard let characteristic = fff6Characteristic,
              let peripheral = cubePeripheral else {
            print("ACK aborted: missing characteristic/peripheral")
            return
        }

        // Check write permission
        guard characteristic.properties.contains(.write) || characteristic.properties.contains(.writeWithoutResponse) else {
            print("Cannot send ACK: FFF6 write not permitted")
            return
        }

        guard original.count >= 7 else {
            print("ACK aborted: original packet too short")
            return
        }

        var ack = Data()
        ack.append(0xFE)
        ack.append(0x09)                // fixed ACK length
        ack.append(contentsOf: original[2..<7])  // opcode + timestamp

        let crc = crc16Modbus(ack)
        ack.append(UInt8(crc & 0xFF))
        ack.append(UInt8((crc >> 8) & 0xFF))

        // Pad to AES block size (32 bytes)
        while ack.count < 32 { ack.append(0x00) }

        guard let encrypted = aesEncryptECB(input: ack, key: aesKeyData) else {
            print("Failed to encrypt ACK")
            return
        }

        print("Sending ENCRYPTED ACK:", encrypted.hexString)

        let writeType: CBCharacteristicWriteType = characteristic.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
        peripheral.writeValue(encrypted, for: characteristic, type: writeType)
    }

}
