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
    /// 设备回读的扫描参数（DD0107 回 12 字节：DD|芯片|周期|m1 m2 m3 m4|方向|键值|count3）
    @Published var devChip: Int = -1
    @Published var devPeriod: Int = -1
    @Published var devModules: [Int] = []
    @Published var devDir: Int = -1
    @Published var devKey: Int = -1
    @Published var devCount: Int = -1
    private var stateWindow: Date = .distantPast
    /// 最近一次发 A2/A3 的时间，用于区分「本次发射的回读」和「环境里收到的其他信号」
    private var txAt: Date = .distantPast
    @Published var lastSignalIsMine = false
    func armStateRead() { stateWindow = Date().addingTimeInterval(3) }
    @Published var scanAddr: String = ""
    @Published var lastRecord: String = ""
    @Published var lastCodeAddr: String = ""
    @Published var lastSignal: Signal?
    @Published var deviceRecords: [DeviceRecord] = []
    @Published var deviceRecordCount = 0
    @Published var syncing = false
    private var pendingCount = false
    private var listBuf: [UInt8] = []
    private var listExpected = 0
    private var listTimer: Timer?
    @Published var rxFrameCount = 0

    struct DeviceRecord: Identifiable, Equatable {
        let id = UUID()
        var index = 0
        var chipCode = 0
        var chipLabel = ""
        var freq = ""
        var period = 90
        var count = 0
        var codeStr = ""
        var keyStr = ""
        var bytes: [UInt8] = []
        var hex: String { bytes.map { String(format: "%02X", $0) }.joined() }
    }

    struct Signal: Equatable {
        var group = 0
        var chipLabel = ""
        var chipCode = 0
        var freqLabel = ""
        var period = 90
        var count = 0
        var codeStr = ""
        var keyStr = ""
        var rawHex = ""
    }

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

    /// 写入回执信号：用 withResponse 写时等设备确认，避免连发时后几帧被丢
    private var ackSem: DispatchSemaphore?

    func sendData(_ data: Data) {
        if data.count >= 3 && data[0] == 0xDD && data[1] == 0x01 && (data[2] == 0x07 || data[2] == 0x0D) {
            armStateRead()
        }
        if data.count >= 3 && data[0] == 0xDD && data[1] == 0x0C && (data[2] == 0xA2 || data[2] == 0xA3) {
            txAt = Date()
        }
        guard let p = peripheral, let ch = writeChar else {
            append(.sys, "未连接或未找到 FFE1 特征")
            return
        }
        // 特征同时支持 write 与 writeNR 时优先用带回执的 write：
        // 连发多条指令时只有带回执才能保证上一帧已被设备接收
        let useAck = !ch.properties.contains(.writeWithoutResponse) && ch.properties.contains(.write)
        let type: CBCharacteristicWriteType = useAck ? .withResponse : .withoutResponse
        let mtu = p.maximumWriteValueLength(for: type)
        let chunkSize = max(20, min(mtu, 182))
        writeQueue.async { [weak self] in
            guard let self = self else { return }
            var idx = 0
            while idx < data.count {
                let end = min(idx + chunkSize, data.count)
                let chunk = data.subdata(in: idx..<end)
                self.append(.tx, chunk.hexString)
                if useAck {
                    let sem = DispatchSemaphore(value: 0)
                    self.ackSem = sem
                    p.writeValue(chunk, for: ch, type: .withResponse)
                    _ = sem.wait(timeout: .now() + 0.6)
                    Thread.sleep(forTimeInterval: 0.02)
                } else {
                    p.writeValue(chunk, for: ch, type: .withoutResponse)
                    Thread.sleep(forTimeInterval: 0.04)
                }
                idx = end
            }
        }
    }

    var writeModeText: String {
        guard let ch = writeChar else { return "无写入特征" }
        return ch.properties.contains(.write) ? "write(带回执)" : "writeNR"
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

    // MARK: - 通知分流（同步设备记录时按字节累加，平时按帧解析）
    private func handleIncoming(_ data: Data) {
        let bytes = Array(data)

        // 1) 正在等记录总数：设备回一个字节 = 条数
        if pendingCount {
            if bytes.count == 1 && bytes[0] != 0xDE {
                pendingCount = false
                let n = Int(bytes[0])
                DispatchQueue.main.async {
                    self.deviceRecordCount = n
                    self.append(.sys, "设备存储总数 \(n) 条")
                }
                startListSync(expected: n)
                return
            }
            if bytes.count == 2 && bytes[0] == 100 && bytes[1] <= 100 {
                DispatchQueue.main.async { self.battery = Int(bytes[1]) }
                return
            }
        }

        // 2) 正在读记录列表：把裸字节累加（设备直接吐 11×N 字节，不带 DD 头）
        if syncing {
            let isBattery16 = bytes.count == 16 && bytes[0] <= 100 && bytes[1] <= 100
            let isBattery2 = bytes.count == 2 && bytes[0] == 100 && bytes[1] <= 100
            let isHeartbeat = bytes.count == 1
            if isBattery16 { handleHandshake(data); return }
            if isBattery2 {
                DispatchQueue.main.async { self.battery = Int(bytes[1]) }
                return
            }
            if isHeartbeat {
                if bytes[0] == 0xDE { handleHandshake(data) }
                return
            }
            listBuf.append(contentsOf: bytes)
            listTimer?.invalidate()
            if listBuf.count >= listExpected && listExpected > 0 {
                finalizeList()
            } else {
                listTimer = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: false) { [weak self] _ in
                    self?.finalizeList()
                }
            }
            return
        }

        // 3) 平时：单字节状态 / DD 帧 / 握手帧
        if bytes.count == 1 && !(data[0] == 0xDD) {
            if [0x02, 0xA1, 0xA0, 0x66, 0x65].contains(bytes[0]) {
                handleCodeFrame(data)
            } else {
                handleHandshake(data)
            }
            return
        }
        if bytes[0] == 0xDD {
            handleCodeFrame(data)
            return
        }
        handleHandshake(data)
    }

    /// 清掉字节流状态：切换页面 / 停止接收后调用，避免半截记录被拼成乱码
    func resetStream() {
        listTimer?.invalidate()
        listTimer = nil
        listBuf.removeAll()
        listExpected = 0
        pendingCount = false
        DispatchQueue.main.async { self.syncing = false }
    }

    private func startListSync(expected: Int) {
        listExpected = expected * 11
        listBuf.removeAll()
        DispatchQueue.main.async { self.syncing = true }
        if expected == 0 {
            DispatchQueue.main.async { self.deviceRecords.removeAll() }
            endListSync()
            return
        }
        sendHex("DD0109")
        append(.sys, "读取设备记录 DD0109，预期 \(expected) 条")
        listTimer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: false) { [weak self] _ in
            self?.finalizeList()
        }
    }

    private func finalizeList() {
        listTimer?.invalidate()
        listTimer = nil
        let buf = listBuf
        listBuf.removeAll()
        let count = buf.count / 11
        var out: [DeviceRecord] = []
        if count > 0 {
            for i in 0..<count {
                let chunk = Array(buf[(11 * i)..<(11 * i + 11)])
                if let rec = CmdTable.decodeRecord(chunk) {
                    var dr = DeviceRecord()
                    dr.index = i + 1
                    dr.chipCode = rec.chipCode
                    dr.chipLabel = rec.chipLabel
                    dr.freq = rec.freq
                    dr.period = rec.period
                    dr.bytes = chunk
                    dr.codeStr = rec.code
                    dr.keyStr = rec.keys.map { "\($0)" }.joined()
                    dr.count = CmdTable.recvCount(chip: rec.chipCode, Int(chunk[3]), Int(chunk[4]), Int(chunk[5]))
                    out.append(dr)
                }
            }
        }
        DispatchQueue.main.async {
            self.deviceRecords = out
            self.deviceRecordCount = out.count
            self.append(.sys, "同步完成：\(out.count) 条记录")
        }
        endListSync()
    }

    private func endListSync() {
        DispatchQueue.main.async { self.syncing = false }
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
            case 0x65: setState("发射/扫描已完成")
            default: break
            }
            return
        }
        // 扫描进度帧：DD 00 00 XX / DD 00 XX / DD 03 XX XX XX
        if b0 == 0xDD {
            var progress: Int? = nil
            if data.count == 4 { progress = (Int(data[1]) << 16) | (Int(data[2]) << 8) | Int(data[3]) }
            if data.count == 3 { progress = (Int(data[1]) << 8) | Int(data[2]) }
            if data.count == 5 && data[1] == 0x03 {
                progress = (Int(data[2]) << 16) | (Int(data[3]) << 8) | Int(data[4])
            }
            if let n = progress {
                DispatchQueue.main.async { self.scanCounter = n }
                append(.sys, "扫描计数 \(n)")
                return
            }
        }

        // 设备回读的扫描参数：DD|芯片|周期|m1 m2 m3 m4|方向|键值|count3（12 字节）
        // 必须优先判定，否则会被下面 11 字节记录分支误当成一条码值
        if b0 == 0xDD && data.count == 12, Date() < stateWindow, data[1] <= 9, data[7] <= 1 {
            stateWindow = .distantPast
            let chip = Int(data[1]), period = Int(data[2])
            let mods = [Int(data[3]), Int(data[4]), Int(data[5]), Int(data[6])]
            let dir = Int(data[7]), key = Int(data[8])
            let cnt = (Int(data[9]) << 16) | (Int(data[10]) << 8) | Int(data[11])
            DispatchQueue.main.async {
                self.devChip = chip; self.devPeriod = period
                self.devModules = mods; self.devDir = dir; self.devKey = key; self.devCount = cnt
                self.scanCounter = cnt
            }
            append(.sys, "设备参数回读：芯片 \(CmdTable.chip(chip).label) · 周期 \(period) · 模块 \(mods.map { String(format: "%02X", $0) }.joined(separator: " ")) · \(dir == 1 ? "倒扫" : "正扫") · 键值 \(String(format: "%02X", key)) · 计数 \(cnt)")
            return
        }

        // 设备记录帧：DD + 11 字节（频率码|周期|芯片|码4字节|键值...）
        if b0 == 0xDD && data.count == 12, data[1] <= 9, data[3] <= 5 {
            let raw = Array(data[1..<12])
            if let rec = CmdTable.decodeRecord(raw) {
                let hex = data.hexString.replacingOccurrences(of: " ", with: "")
                if !deviceRecords.contains(where: { $0.hex == hex }) {
                    var dr = DeviceRecord()
                    dr.index = deviceRecords.count + 1
                    dr.chipCode = rec.chipCode
                    dr.chipLabel = rec.chipLabel
                    dr.freq = rec.freq
                    dr.period = rec.period
                    dr.bytes = raw
                    dr.codeStr = rec.code
                    dr.keyStr = rec.keys.map { "\($0)" }.joined()
                    dr.count = raw.count > 5 ? CmdTable.recvCount(chip: rec.chipCode, Int(raw[3]), Int(raw[4]), Int(raw[5])) : 0
                    DispatchQueue.main.async { self.deviceRecords.append(dr) }
                }
                var sig = Signal()
                sig.chipCode = rec.chipCode
                sig.chipLabel = rec.chipLabel
                sig.freqLabel = rec.freq
                sig.period = rec.period
                sig.codeStr = rec.code
                sig.keyStr = rec.keys.map { "\($0)" }.joined()
                sig.count = raw.count > 4 ? CmdTable.recvCount(chip: rec.chipCode, Int(raw[3]), Int(raw[4]), Int(raw[5])) : 0
                sig.rawHex = data.hexString.replacingOccurrences(of: " ", with: "")
                let mine = Date().timeIntervalSince(txAt) < 6
                DispatchQueue.main.async {
                    self.lastRecord = "\(rec.freq)M · \(rec.chipLabel) · \(rec.period)us · \(rec.code) · K\(rec.keyText)"
                    self.lastSignal = sig
                    self.lastSignalIsMine = mine
                    self.rxFrameCount += 1
                }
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
            let b5 = Int(data[5]), b6 = Int(data[6]), b7 = Int(data[7])
            let f = freq < BLEManager.freqNames.count ? BLEManager.freqNames[freq] : "?\(freq)"
            let pr = proto < BLEManager.protoNames.count ? BLEManager.protoNames[proto] : "?\(proto)"
            let chipIdx = proto == 0 ? 0 : (proto == 1 ? 1 : proto)
            let cnt = CmdTable.recvCount(chip: chipIdx, b5, b6, b7)
            let codeStr = CmdTable.recvCode(chip: chipIdx, b5, b6, b7)
            let keyStr = CmdTable.recvKey(chip: chipIdx, b5, b6, b7)
            var sig = Signal()
            sig.group = idx
            sig.chipCode = chipIdx
            sig.chipLabel = CmdTable.chip(chipIdx).label
            sig.freqLabel = f
            sig.period = width
            sig.count = cnt
            sig.codeStr = codeStr
            sig.keyStr = keyStr
            sig.rawHex = data.hexString.replacingOccurrences(of: " ", with: "")
            DispatchQueue.main.async {
                self.lastSignal = sig
                self.rxFrameCount += 1
                self.lastCodeAddr = codeStr
                self.lastCode = "\(f)M · \(pr) · \(width)us · 第 \(idx) 组"
                self.deviceState = "收到第 \(idx) 组码"
            }
            append(.sys, "学习到码：\(f)M / \(pr) / \(width)us / 码值 \(codeStr) / 按键 \(keyStr)")
            if UserDefaults.standard.bool(forKey: "autoSave") {
                CodeStore.shared.add(SavedCode(group: idx, freq: f, proto: pr, width: width,
                                               code: codeStr, recordHex: nil, keys: keyStr, addr: codeStr))
            }
        }
    }

    func syncDeviceRecords() {
        deviceRecords.removeAll()
        deviceRecordCount = 0
        pendingCount = true
        sendHex("DD010C")
        append(.sys, "查询设备记录总数 DD010C")
    }

    func deleteDeviceRecord(at index: Int) {
        sendHex(CmdTable.deleteDeviceRecord(index))
        deviceRecords.removeAll { $0.index == index }
    }

    func transmit(recordHex: String) {
        let h = recordHex.uppercased()
        guard h.count >= 22 else {
            append(.sys, "没有 11 字节记录，无法发射（先用「改用扫描帧发射」）")
            return
        }
        append(.sys, "发射已选记录 DD0CA4\(h)（单次，不重发）")
        sendHex("DD0CA4" + String(h.prefix(22)))
    }

    /// 用扫描发射帧（0CA2）重发一条记录：按记录的频率自动选模块
    func transmitAsScan(_ bytes: [UInt8]) {
        guard bytes.count >= 6 else { return }
        let freqIdx = Int(bytes[0]), period = Int(bytes[1]), chip = Int(bytes[2])
        let freqLabel = freqIdx < BLEManager.freqNames.count ? BLEManager.freqNames[freqIdx] : ""
        var mods = [5, 1, 3, 1]
        switch freqLabel {
        case "315": mods = [2, 1, 3, 1]
        case "433": mods = [5, 0, 3, 1]
        case "430": mods = [5, 1, 2, 1]
        case "418": mods = [5, 1, 3, 0]
        default: break
        }
        let count = CmdTable.recvCount(chip: chip, Int(bytes[3]), Int(bytes[4]), Int(bytes[5]))
        let frame = CmdTable.frameRaw(cmd: "A2", modules: mods, period: period,
                                      chip: chip, direction: 0, keyByte: Int(bytes[5]), count: count)
        append(.sys, "扫描帧发射 (\(freqLabel)M, 计数 \(count)) \(frame)")
        sendHex(frame)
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
        handleIncoming(data)
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didWriteValueFor characteristic: CBCharacteristic,
                    error: Error?) {
        ackSem?.signal()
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