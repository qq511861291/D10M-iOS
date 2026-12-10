import Foundation
import CoreBluetooth

struct LogEntry: Identifiable {
    let id = UUID()
    var date: Date
    let dir: Dir
    let text: String
    var count: Int = 1

    enum Dir: String {
        case tx = "TX"
        case rx = "RX"
        case sys = "··"
    }

    var timeText: String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f.string(from: date)
    }

    var line: String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SSS"
        return "\(f.string(from: date))  \(dir.rawValue)  \(text)" + (count > 1 ? "  ×\(count)" : "")
    }
}

struct FoundDevice: Identifiable {
    let id: UUID
    let name: String
    let rssi: Int
    let peripheral: CBPeripheral
}

final class BLEManager: NSObject, ObservableObject {
    static let shared = BLEManager()

    // MARK: - UUIDs (来自 APK 反编译)
    static let svcUUID   = CBUUID(string: "0000FFE0-0000-1000-8000-00805F9B34FB")
    static let notifyChr = CBUUID(string: "0000FFE1-0000-1000-8000-00805F9B34FB")
    static let extraChr  = CBUUID(string: "0000FFE2-0000-1000-8000-00805F9B34FB")

    @Published var devices: [FoundDevice] = []
    @Published var isScanning = false
    @Published var isConnected = false
    @Published var connectedName = ""
    @Published var logs: [LogEntry] = []
    @Published var battery: Int? = nil
    @Published var mac: String = ""
    @Published var autoHandshake = true
    @Published var lastCode = ""
    @Published var deviceState = ""
    @Published var scanCounter: Int = -1
    @Published var scanAddr: String = ""
    @Published var lastRecord: String = ""
    @Published var lastCodeAddr: String = ""
    private var streamBuf: [UInt8] = []

    /// 计数 → 8 位三态地址码（0/1/F），6561 = 3^8
    static func tritString(_ n: Int) -> String {
        var v = max(0, min(6560, n))
        var digits = [Int](repeating: 0, count: 8)
        for i in (0..<8).reversed() {
            digits[i] = v % 3
            v /= 3
        }
        return digits.map { $0 == 2 ? "F" : "\($0)" }.joined()
    }

    static let freqNames = ["303","310","315","330","350","370","390","418","430","433","432","431","434","433.92"]
    static let protoNames = ["2262","1527","23Bit","32Bit","64Bit","60Bit","61Bit","52Bit","5326","28Bit","50Bit","56Bit","72Bit","68Bit"]
    @Published var centralState = "初始化中"
    @Published var status = "未连接"

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var writeChar: CBCharacteristic?
    private var extraChar: CBCharacteristic?
    private let writeQueue = DispatchQueue(label: "d10m.ble.write")
    private var didAckAuth = false
    private var didLogin = false
    /// 原版在服务发现后写 FFE2：先 E7F6，再 "E555"+ASCII(密码) 即 E5 55 31 32 33 34 35 36
    static let loginFrames = ["E7F6", "E555313233343536"]

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    // MARK: - 扫描
    func startScan() {
        guard central.state == .poweredOn else { return }
        devices.removeAll()
        isScanning = true
        central.scanForPeripherals(withServices: nil,
                                   options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        let t = DispatchTime.now() + 8
        DispatchQueue.main.asyncAfter(deadline: t) { [weak self] in self?.stopScan() }
    }

    func stopScan() {
        central.stopScan()
        isScanning = false
    }

    func connect(_ item: FoundDevice) {
        stopScan()
        peripheral = item.peripheral
        item.peripheral.delegate = self
        status = "连接中…"
        central.connect(item.peripheral, options: nil)
    }

    func disconnect() {
        if let p = peripheral { central.cancelPeripheralConnection(p) }
    }

    // MARK: - 发送
    func sendHex(_ hex: String) {
        guard let data = Data(hexString: hex), !data.isEmpty else {
            append(.sys, "无效的十六进制: \(hex)")
            return
        }
        sendData(data)
    }

    /// 密码登录（FFE2）：设备回 55 01 才算通过
    func sendLoginFrames() {
        guard let p = peripheral, let ch = extraChar else {
            append(.sys, "未找到 FFE2，跳过密码登录")
            return
        }
        didLogin = true
        let frames = BLEManager.loginFrames.compactMap { Data(hexString: $0) }
        writeQueue.async { [weak self] in
            guard let self = self else { return }
            for (i, f) in frames.enumerated() {
                if i > 0 { Thread.sleep(forTimeInterval: 0.15) }
                self.append(.tx, "FFE2 " + f.hexString)
                p.writeValue(f, for: ch, type: .withResponse)
            }
        }
    }

    func sendData(_ data: Data) {
        guard let p = peripheral, let ch = writeChar else {
            append(.sys, "未连接或未找到 FFE1 特征")
            return
        }
        let mtu = p.maximumWriteValueLength(for: .withoutResponse)
        let chunkSize = max(20, min(mtu, 182))
        writeQueue.async { [weak self] in
            guard let self = self else { return }
            var idx = 0
            while idx < data.count {
                let end = min(idx + chunkSize, data.count)
                let chunk = data.subdata(in: idx..<end)
                self.append(.tx, chunk.hexString)
                p.writeValue(chunk, for: ch, type: .withResponse)
                idx = end
                Thread.sleep(forTimeInterval: 0.03)
            }
        }
    }

    // MARK: - 日志
    func append(_ dir: LogEntry.Dir, _ text: String) {
        let now = Date()
        DispatchQueue.main.async {
            // 心跳这类重复帧折叠成计数，避免 2 秒一条把日志刷满
            if var last = self.logs.last, last.dir == dir, last.text == text,
               now.timeIntervalSince(last.date) < 3.0 {
                last.count += 1
                last.date = now
                self.logs[self.logs.count - 1] = last
                return
            }
            self.logs.append(LogEntry(date: now, dir: dir, text: text))
            if self.logs.count > 1200 { self.logs.removeFirst(self.logs.count - 1200) }
        }
    }

    func clearLogs() { logs.removeAll() }

    var logText: String { logs.map { $0.line }.joined(separator: "\n") }

    // MARK: - 字节流拆帧（设备会把多帧合并进一次通知，按帧长逐段切开）
    private func parseStream(_ bytes: [UInt8]) {
        streamBuf.append(contentsOf: bytes)
        var guardCount = 0
        while !streamBuf.isEmpty && guardCount < 400 {
            guardCount += 1
            let b0 = streamBuf[0]
            if b0 == 0xDD {
                // 扫描进度 DD 00 00 XX
                if streamBuf.count >= 4 && streamBuf[1] == 0x00 && streamBuf[2] == 0x00 {
                    let n = Int(streamBuf[3])
                    DispatchQueue.main.async { self.scanCounter = n }
                    append(.sys, "扫描计数 \(n)")
                    streamBuf.removeFirst(4)
                    continue
                }
                // 自身扫描/发射帧回显 DD 0C A3/A2/06/08 …
                if streamBuf.count >= 14 && streamBuf[1] == 0x0C &&
                    [0xA3, 0xA2, 0x06, 0x08].contains(streamBuf[2]) {
                    streamBuf.removeFirst(14)
                    continue
                }
                // 设备记录 DD + 11 字节
                if streamBuf.count >= 12 && streamBuf[1] <= 9 && streamBuf[3] <= 5 && streamBuf[2] > 0 {
                    let raw = Array(streamBuf[1..<12])
                    if let rec = CmdTable.decodeRecord(raw) {
                        DispatchQueue.main.async {
                            self.lastRecord = "\(rec.freq)M · \(rec.chipLabel) · \(rec.period)us · \(rec.code) · K\(rec.keyText)"
                        }
                        _ = CodeStore.shared.add(SavedCode(group: 0, freq: rec.freq, proto: rec.chipLabel,
                                                           width: rec.period, code: rec.code,
                                                           recordHex: rec.hex, keys: rec.keyText))
                        append(.sys, "设备记录：\(rec.freq)M / \(rec.chipLabel) / \(rec.code)")
                        streamBuf.removeFirst(12)
                        continue
                    }
                }
                // 学习码 DD 组号 … 共 8 字节
                if streamBuf.count >= 8 {
                    handleCodeFrame(Data(streamBuf[0..<8]))
                    streamBuf.removeFirst(8)
                    continue
                }
                break
            }
            // 0x64 电量/设备号帧
            if b0 == 0x64 && streamBuf.count >= 15 {
                handleHandshake(Data(streamBuf[0..<15]))
                streamBuf.removeFirst(15)
                continue
            }
            // 单字节状态 / DE 心跳
            handleCodeFrame(Data([b0]))
            if b0 != 0xDE && b0 != 0xC3 { handleHandshake(Data([b0])) }
            streamBuf.removeFirst(1)
        }
        if streamBuf.count > 512 { streamBuf.removeAll() }
    }

    // MARK: - 学习码帧 / 状态帧（ReceiveActivity 的分支）
    private func handleCodeFrame(_ data: Data) {
        guard data.count >= 1 else { return }
        let b0 = data[0]
        if data.count == 1 {
            switch b0 {
            case 0x02: setState("待机（接收模式）")
            case 0xA1: setState("接收中，等遥控器触发")
            case 0xA0: setState("已停止")
            case 0x66: setState("存储已满")
            default: break
            }
            return
        }
        // 扫描进度帧：DD 00 00 XX / DD 00 XX / DD 03 XX XX XX
        if b0 == 0xDD {
            var progress: Int? = nil
            if data.count == 4 && data[1] == 0x00 && data[2] == 0x00 { progress = Int(data[3]) }
            if data.count == 3 && data[1] == 0x00 { progress = (Int(data[1]) << 8) | Int(data[2]) }
            if data.count == 5 && data[1] == 0x03 {
                progress = (Int(data[2]) << 16) | (Int(data[3]) << 8) | Int(data[4])
            }
            if let n = progress {
                DispatchQueue.main.async { self.scanCounter = n }
                append(.sys, "扫描计数 \(n)")
                return
            }
        }

        // 设备记录帧：DD + 11 字节（频率码|周期|芯片|码4字节|键值...）
        if b0 == 0xDD && data.count == 12, data[1] <= 9, data[3] <= 5 {
            let raw = Array(data[1..<12])
            if let rec = CmdTable.decodeRecord(raw) {
                DispatchQueue.main.async { self.lastRecord = "\(rec.freq)M · \(rec.chipLabel) · \(rec.period)us · \(rec.code) · K\(rec.keyText)" }
                if CodeStore.shared.add(SavedCode(group: 0, freq: rec.freq, proto: rec.chipLabel,
                                                 width: rec.period, code: rec.code,
                                                 recordHex: rec.hex, keys: rec.keyText)) {
                    append(.sys, "存入码库：\(rec.freq)M / \(rec.chipLabel) / \(rec.code)")
                }
                return
            }
        }

        // 学习码帧：DD | 组号 | 频率索引 | 脉宽us | 协议索引 | 码值3字节
        if b0 == 0xDD && data.count >= 8 {
            let idx = Int(data[1])
            let freq = Int(data[2])
            let width = Int(data[3])
            let proto = Int(data[4])
            let code = data.subdata(in: 5..<8).hexString.replacingOccurrences(of: " ", with: "")
            let f = freq < BLEManager.freqNames.count ? BLEManager.freqNames[freq] : "?\(freq)"
            let pr = proto < BLEManager.protoNames.count ? BLEManager.protoNames[proto] : "?\(proto)"
            let value = (Int(data[5]) << 16) | (Int(data[6]) << 8) | Int(data[7])
            // 用「实时地址码」的写法表示收到的码：2262 是 0/F/1 三态 8 位，1527 是 10 位十进制
            let chipIdx = proto <= 5 ? proto : 0
            let addr = CmdTable.addressCode(chip: chipIdx, count: value + 1)
            DispatchQueue.main.async {
                self.lastCodeAddr = addr
                self.lastCode = "\(f)M · \(pr) · \(width)us · 第 \(idx) 组"
                self.deviceState = "收到第 \(idx) 组码"
            }
            CodeStore.shared.add(SavedCode(group: idx, freq: f, proto: pr, width: width,
                                           code: code, recordHex: nil, keys: nil, addr: addr))
            append(.sys, "学习到码：\(f)M / \(pr) / \(width)us / 地址码 \(addr) / 原始 \(code)")
        }
    }

    private func setState(_ s: String) {
        DispatchQueue.main.async { self.deviceState = s }
        append(.sys, "设备状态：\(s)")
    }

    // MARK: - 握手（按反编译逻辑：C3 / DE / 0x64 电量+MAC 帧）
    private func handleHandshake(_ data: Data) {
        guard autoHandshake, data.count >= 1 else { return }
        let b0 = data[0]
        if data.count == 1 && b0 == 0xC3 {
            append(.sys, "设备询问 C3 → 回 C3")
            sendHex("C3")
            return
        }
        if data.count == 1 && b0 == 0xDE {
            // 设备每约 2 秒播报一次 DE（心跳），照原版回一字节即可，不写系统行免得刷屏
            sendHex("DE")
            return
        }
        if b0 == 0x64 && (data.count == 15 || data.count == 16) {
            let level = Int(data[1])
            var macBytes = [UInt8]()
            if data.count >= 15 {
                // 原版取 p18[3..14]：0x64 与电量之后还有 1 字节状态，MAC 是其后 12 字节
                for i in 3..<15 { macBytes.append(data[i]) }
            }
            let macStr = macBytes.map { String(format: "%02X", $0) }.joined()
            DispatchQueue.main.async {
                self.battery = level
                self.mac = macStr
            }
            append(.sys, "电量 \(level)%  MAC \(macStr)")
            if !didAckAuth {
                didAckAuth = true
                sendHex("DD010C")
            }
        }
    }
}

// MARK: - CBCentralManagerDelegate
extension BLEManager: CBCentralManagerDelegate {

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            centralState = "蓝牙已开启"
        case .poweredOff:
            centralState = "蓝牙未开启"
        case .unauthorized:
            centralState = "未授权蓝牙"
        default:
            centralState = "蓝牙不可用"
        }
    }

    func centralManager(_ central: CBCentralManager,
                        didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any],
                        rssi RSSI: NSNumber) {
        let name = advertisementData[CBAdvertisementDataLocalNameKey] as? String
            ?? peripheral.name
            ?? ""
        guard !name.isEmpty else { return }
        let item = FoundDevice(id: peripheral.identifier,
                               name: name,
                               rssi: RSSI.intValue,
                               peripheral: peripheral)
        if let i = devices.firstIndex(where: { $0.id == item.id }) {
            devices[i] = item
        } else {
            devices.append(item)
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        isConnected = true
        connectedName = peripheral.name ?? "未知设备"
        status = "已连接，发现服务…"
        didAckAuth = false
        didLogin = false
        append(.sys, "已连接 \(connectedName)")
        peripheral.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        status = "连接失败"
        append(.sys, "连接失败: \(error?.localizedDescription ?? "-")")
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        isConnected = false
        writeChar = nil
        extraChar = nil
        didLogin = false
        status = "已断开"
        append(.sys, "连接断开 \(error?.localizedDescription ?? "")")
    }
}

// MARK: - CBPeripheralDelegate
extension BLEManager: CBPeripheralDelegate {

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let services = peripheral.services else { return }
        for s in services {
            append(.sys, "服务 \(s.uuid.uuidString)")
            if s.uuid == BLEManager.svcUUID {
                peripheral.discoverCharacteristics(nil, for: s)
            }
        }
        if services.isEmpty { status = "未发现任何服务" }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didDiscoverCharacteristicsFor service: CBService,
                    error: Error?) {
        guard let chars = service.characteristics else { return }
        for c in chars {
            append(.sys, "特征 \(c.uuid.uuidString) [\(BLEManager.props(c.properties))]")
            if c.uuid == BLEManager.notifyChr {
                writeChar = c
                peripheral.setNotifyValue(true, for: c)
            } else if c.uuid == BLEManager.extraChr {
                extraChar = c
                peripheral.setNotifyValue(true, for: c)
            }
        }
        if writeChar != nil {
            status = "就绪"
            append(.sys, "FFE1 已就绪，可以发送指令")
            if !didLogin { sendLoginFrames() }
        } else if service.uuid == BLEManager.svcUUID {
            status = "服务里没有 FFE1"
        }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didUpdateValueFor characteristic: CBCharacteristic,
                    error: Error?) {
        guard let data = characteristic.value, !data.isEmpty else { return }
        if characteristic.uuid == BLEManager.extraChr {
            append(.rx, "FFE2 " + data.hexString)
            if data.count == 2 && data[0] == 0x55 && data[1] == 0x01 {
                append(.sys, "APP 密码连接成功")
                DispatchQueue.main.async { self.status = "已登录" }
            }
            return
        }
        append(.rx, data.hexString)
        parseStream(Array(data))
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didWriteValueFor characteristic: CBCharacteristic,
                    error: Error?) {
        if let e = error {
            append(.sys, "写入失败 \(characteristic.uuid.uuidString): \(e.localizedDescription)")
        }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didUpdateNotificationStateFor characteristic: CBCharacteristic,
                    error: Error?) {
        if let e = error { append(.sys, "订阅失败 \(characteristic.uuid): \(e.localizedDescription)") }
    }

    static func props(_ p: CBCharacteristicProperties) -> String {
        var a: [String] = []
        if p.contains(.read) { a.append("read") }
        if p.contains(.write) { a.append("write") }
        if p.contains(.writeWithoutResponse) { a.append("writeNR") }
        if p.contains(.notify) { a.append("notify") }
        if p.contains(.indicate) { a.append("indicate") }
        return a.joined(separator: ",")
    }
}

// MARK: - 工具
extension Data {
    var hexString: String {
        map { String(format: "%02X", $0) }.joined(separator: " ")
    }

    init?(hexString: String) {
        let clean = hexString.uppercased().filter { $0.isHexDigit }
        guard clean.count % 2 == 0, !clean.isEmpty else { return nil }
        var bytes = [UInt8]()
        var idx = clean.startIndex
        while idx < clean.endIndex {
            let next = clean.index(idx, offsetBy: 2)
            guard let b = UInt8(clean[idx..<next], radix: 16) else { return nil }
            bytes.append(b)
            idx = next
        }
        self = Data(bytes)
    }
}