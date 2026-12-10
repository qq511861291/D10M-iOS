import Foundation

/// 协议表来源：官方 APK（指令字节）+ 参考版小程序 v3.0.1 实机协议（芯片/频率/记录结构）
struct ChipDef {
    let code: Int
    let label: String
    let period: Int       // 默认周期 us
    let keyByte: Int      // 默认键值字节
    let maxCount: Int     // 计数上限
    let forceModules: [Int]?
}

struct Cmd {
    let title: String
    let hex: String
}

struct FreqItem {
    let code: Int
    let label: String
}

enum CmdTable {
    static let common: [Cmd] = [
        Cmd(title: "握手 DE", hex: "DE"),
        Cmd(title: "读记录数", hex: "DD010C"),
        Cmd(title: "查询设备", hex: "DD010D"),
        Cmd(title: "读全部记录", hex: "DD0109"),
        Cmd(title: "停止接收", hex: "DD0102"),
        Cmd(title: "停止扫描", hex: "DD0105"),
        Cmd(title: "进入扫描", hex: "DD0107"),
        Cmd(title: "息屏", hex: "DD0114"),
        Cmd(title: "关机", hex: "DD0115"),
        Cmd(title: "版本", hex: "DD020B"),
        Cmd(title: "测试 C3", hex: "C3")
    ]
    /// 官方 APK：模块字节 = 下拉序号 - 1；「无」= 每路自己的关闭码（不是 0）
    static let moduleFreqs: [[FreqItem]] = [
        [FreqItem(code: 5, label: "无"), FreqItem(code: 0, label: "303M"), FreqItem(code: 1, label: "310M"),
         FreqItem(code: 2, label: "315M"), FreqItem(code: 3, label: "330M"), FreqItem(code: 4, label: "350M")],
        [FreqItem(code: 1, label: "无"), FreqItem(code: 0, label: "433M")],
        [FreqItem(code: 3, label: "无"), FreqItem(code: 0, label: "370M"), FreqItem(code: 1, label: "390M"),
         FreqItem(code: 2, label: "430M")],
        [FreqItem(code: 1, label: "无"), FreqItem(code: 0, label: "418M")]
    ]

    static let chips: [ChipDef] = [
        ChipDef(code: 0, label: "2262", period: 90, keyByte: 0xC0, maxCount: 6561, forceModules: nil),
        ChipDef(code: 1, label: "1527", period: 90, keyByte: 0x08, maxCount: 1048576, forceModules: nil),
        ChipDef(code: 2, label: "23Bit早期", period: 62, keyByte: 0x10, maxCount: 8388608, forceModules: [5, 0, 3, 1]),
        ChipDef(code: 3, label: "23Bit后期", period: 62, keyByte: 0x10, maxCount: 8388608, forceModules: [5, 0, 3, 1]),
        ChipDef(code: 4, label: "23Bit全部", period: 62, keyByte: 0x10, maxCount: 8388608, forceModules: [5, 0, 3, 1]),
        ChipDef(code: 5, label: "61Bit", period: 75, keyByte: 0x0C, maxCount: 16777215, forceModules: nil)
    ]

    static func chip(_ code: Int) -> ChipDef { chips.first { $0.code == code } ?? chips[0] }

    /// 下发用的芯片字节：直接就是芯片编号本身（与小程序 SCAN_CHIPS 完全一致）
    /// 2262 = 00、1527 = 01、23Bit早期 = 02、23Bit后期 = 03、23Bit全部 = 04、61Bit = 05
    /// 不再做任何互换，芯片字节与界面选中的芯片永远一一对应
    static func chipByte(_ code: Int) -> Int { code & 0xFF }

    /// 小程序里的原始模板帧（用于自检 A/B）
    static let templateChip00 = "DD0CA2000002005A0001C0000001"   // 2262 模板：芯片 00
    static let templateChip01 = "DD0CA2000002005A010008000001"   // 1527 模板：芯片 01

    // MARK: - 模块字节
    /// 帧内模块字节就是该路下拉的序号（0 = 无）
    /// 每一路「关闭」用的码：就是该路选项表里 label = 无 的那一项
    static func offCode(_ moduleIndex: Int) -> Int {
        let list = moduleFreqs[min(moduleIndex, 3)]
        return list.first { $0.label == "无" }?.code ?? 0
    }

    /// 存量的旧取值（我早期表里有 431/434/432 等已纠正掉的项）要归一成「无」，
    /// 否则会落到默认值 0 上，等于把这一路强行打开
    static func normalizeModule(_ moduleIndex: Int, _ code: Int) -> Int {
        let list = moduleFreqs[min(moduleIndex, 3)]
        return list.contains { $0.code == code } ? code : offCode(moduleIndex)
    }

    static func moduleByte(_ moduleIndex: Int, _ code: Int) -> String {
        String(format: "%02X", normalizeModule(moduleIndex, code))
    }

    /// 启动时把存量的四路模块取值归一：不在当前表里的一律改成「无」，避免静默变成打开
    static func sanitizeStoredModules() {
        let keys = ["fm1", "fm2", "fm3", "fm4"]
        for (i, k) in keys.enumerated() {
            let cur = UserDefaults.standard.object(forKey: k) as? Int
            let def = [2, 0, 2, 0][i]
            let v = normalizeModule(i, cur ?? def)
            UserDefaults.standard.set(v, forKey: k)
        }
    }

    static func startReceive(_ m: [Int]) -> String {
        var s = "DD05A1"
        for i in 0..<4 { s += moduleByte(i, i < m.count ? m[i] : 0) }
        return s
    }

    // MARK: - 键值（K1–K4：0 / 1 / F / H）
    static let keySymbols = ["0", "1", "F", "H"]

    /// 1527：0→0、1→3、F→1、H→2（base-4 权重）
    static func keyDigit(_ v: Int) -> Int {
        switch v {
        case 1: return 3
        case 2: return 1
        case 3: return 2
        default: return 0
        }
    }

    /// 2262 是三态芯片（PT2262 的 12 位三态）：0→0、F→1、1→2，base-3
    static func keyTri(_ v: Int) -> Int {
        switch v {
        case 1: return 2
        case 2: return 1
        default: return 0
        }
    }

    /// 键值字节，按参考版小程序的 encodeScanKeyByte：
    /// 2262：四位三态字符按 base-4 拼（符号表 0/F/H/1 → 0/1/2/3），"0100" → 0x30
    /// 1527：四位各占 1 bit，bit3..bit0
    static func encodeKey(chip: Int, keys: [Int]) -> Int {
        let k = (0..<4).map { $0 < keys.count ? keys[$0] : 0 }
        var v = 0
        if chip == 0 {
            for d in k { v = v * 4 + keyDigit(d) }
        } else {
            for d in k { v = v * 2 + (d == 1 ? 1 : 0) }
        }
        return v & 0xFF
    }

    static func decodeKey(chip: Int, byte: Int) -> [Int] {
        var out = [0, 0, 0, 0]
        let b = byte & 0xFF
        if chip == 0 {
            var v = b
            for i in (0..<4).reversed() {
                let d = v % 4
                v /= 4
                out[i] = d == 0 ? 0 : (d == 1 ? 2 : (d == 2 ? 3 : 1))
            }
        } else {
            for i in 0..<4 { out[i] = (b >> (3 - i)) & 1 }
        }
        return out
    }

    static func keyText(_ keys: [Int]) -> String {
        keys.map { $0 >= 0 && $0 < 4 ? keySymbols[$0] : "0" }.joined()
    }

    // MARK: - 扫描 / 发射帧
    /// DD | 0C | cmd | m1 m2 m3 m4 | period | chip | dir | key | count(3B)
    /// cmd: A3 扫描、A2 发射、06 保存该组、08 保存进度
    static func frame(cmd: String, modules: [Int], period: Int, chip: Int,
                      forward: Bool, keys: [Int], count: Int) -> String {
        var s = "DD0C" + cmd
        for i in 0..<4 { s += moduleByte(i, i < modules.count ? modules[i] : 0) }
        s += String(format: "%02X", max(10, min(255, period)))
        s += String(format: "%02X", chipByte(chip))
        s += forward ? "00" : "01"
        s += String(format: "%02X", encodeKey(chip: chip, keys: keys))
        s += String(format: "%02X%02X%02X",
                    (count >> 16) & 0xFF, (count >> 8) & 0xFF, count & 0xFF)
        return s
    }


    /// 直接指定键值字节的帧（发射记录时用）
    static func frameRaw(cmd: String, modules: [Int], period: Int, chip: Int,
                         direction: Int, keyByte: Int, count: Int) -> String {
        var s = "DD0C" + cmd
        for i in 0..<4 { s += moduleByte(i, i < modules.count ? modules[i] : 0) }
        s += String(format: "%02X", max(10, min(255, period)))
        s += String(format: "%02X", chipByte(chip))
        s += String(format: "%02X", direction == 1 ? 1 : 0)
        s += String(format: "%02X", keyByte & 0xFF)
        s += String(format: "%02X%02X%02X", (count >> 16) & 0xFF, (count >> 8) & 0xFF, count & 0xFF)
        return s
    }

    /// 发射已选记录：DD0CA4 + 11 字节
    static func transmitRecord(_ rec: [UInt8]) -> String {
        var s = "DD0CA4"
        for b in rec.prefix(11) { s += String(format: "%02X", b) }
        return s
    }

    static func deleteDeviceRecord(_ index: Int) -> String {
        String(format: "DD020B%02X", max(1, min(255, index)))
    }

    // MARK: - 地址码
    /// 2262：8 位三态（0/F/1，基数 3）；1527：10 位十进制；其它：6 位十六进制
    static func addressCode(chip: Int, count: Int) -> String {
        let n = max(0, count)
        if chip == 0 {
            var v = max(0, n - 1)
            let sym = ["0", "F", "1"]
            var s = ""
            for _ in 0..<8 {
                s = sym[v % 3] + s
                v /= 3
            }
            return s
        }
        if chip == 1 {
            // 小程序：x((count-1) & 0xFFFFF, 10)，四位符号表 0/F/H/1
            return base4(max(0, n - 1) & 0xFFFFF, 10)
        }
        return String(format: "%06X", n & 0xFFFFFF)
    }

    // MARK: - 11 字节码记录
    struct Record {
        var bytes: [UInt8]
        var freqCode: Int
        var freq: String
        var period: Int
        var chipCode: Int
        var chipLabel: String
        var code: String
        var keys: [Int]

        var hex: String { bytes.map { String(format: "%02X", $0) }.joined() }
        var keyText: String { CmdTable.keyText(keys) }
    }

    static let recordFreqs = ["303", "310", "315", "330", "350", "370", "390", "418", "430", "433"]

    static func decodeRecord(_ raw: [UInt8]) -> Record? {
        guard raw.count >= 11 else { return nil }
        let b = Array(raw.prefix(11))
        // 残帧/错位帧过滤：全 00、全 FF、频率码越界、周期为 0 的一律丢掉
        if b.allSatisfy({ $0 == 0x00 }) || b.allSatisfy({ $0 == 0xFF }) { return nil }
        if Int(b[0]) > 9 || Int(b[2]) > 5 || Int(b[1]) < 10 { return nil }
        let freqCode = Int(b[0])
        let period = Int(b[1])
        let chipCode = Int(b[2])
        let freq = freqCode < recordFreqs.count ? recordFreqs[freqCode] : "?"
        var code = ""
        var keys = [0, 0, 0, 0]
        if chipCode == 0 {
            let v = (Int(b[3]) << 8) | Int(b[4])
            code = base4(v, 8)
            keys = fourDigits(Int(b[5]))
        } else if chipCode == 1 {
            let v = (Int(b[3]) << 12) | (Int(b[4]) << 4) | (Int(b[5]) >> 4 & 0xF)
            code = base4(v, 10)
            let nib = Int(b[5]) & 0xF
            keys = (0..<4).map { (nib >> (3 - $0)) & 1 }
        } else {
            code = b[3..<7].map { String(format: "%02X", $0) }.joined()
            let nib = Int(b[5]) & 0xF
            keys = (0..<4).map { (nib >> (3 - $0)) & 1 }
        }
        return Record(bytes: b, freqCode: freqCode, freq: freq, period: period,
                      chipCode: chipCode,
                      chipLabel: chip(chipCode).label,
                      code: code, keys: keys)
    }

    static func base4(_ value: Int, _ width: Int) -> String {
        let sym = ["0", "F", "H", "1"]
        var v = max(0, value)
        var s = ""
        for _ in 0..<width {
            s = sym[v & 0x3] + s
            v >>= 2
        }
        return s
    }

    private static func fourDigits(_ byte: Int) -> [Int] {
        let sym = ["0", "F", "H", "1"]
        let s = base4(byte, 4)
        return s.map { c in
            if let i = sym.firstIndex(of: String(c)) { return i }
            return 0
        }
    }

    // MARK: - 接收结果显示（与小程序一致：0/F/H/1 四态，2262 用 0/F/1 三态）
    static func tri3(_ value: Int, _ width: Int) -> String {
        let sym = ["0", "F", "1"]
        var v = max(0, value), out = ""
        for _ in 0..<width { out = sym[v % 3] + out; v /= 3 }
        return out
    }

    /// 2262 = 16bit 码值 + 1；1527 = 20bit，低 4 位是按键；其它 = 24bit 原码
    /// 记录里的频率顺序（与设备 11 字节记录第 0 字节对应）
    static let recordFreqList = ["303M","310M","315M","330M","350M","370M","390M","418M","430M","433M"]

    /// 由界面参数拼一条 11 字节设备记录（手机数据没有 recordHex 时用它补）
    static func record11(freq: String, chipCode: Int, period: Int, codeStr: String, keys: [Int]) -> [UInt8]? {
        let freqIdx = recordFreqList.firstIndex(of: freq + "M") ?? recordFreqList.firstIndex(of: freq) ?? 9
        var b: [UInt8] = [UInt8(freqIdx & 0xFF), UInt8(max(10, min(255, period))), UInt8(chipCode & 0xFF), 0, 0, 0]
        let kb = encodeKey(chip: chipCode, keys: keys)
        if chipCode == 0 {
            let code = codeStr.uppercased()
            guard code.count >= 8 else { return nil }
            var v = 0
            for ch in code.prefix(8) {
                let d: Int
                switch ch {
                case "1": d = 2
                case "F": d = 1
                default: d = 0
                }
                v = v * 3 + d
            }
            b[3] = UInt8((v >> 8) & 0xFF)
            b[4] = UInt8(v & 0xFF)
            b[5] = UInt8(kb)
        } else if chipCode == 1 {
            let code = codeStr.uppercased()
            guard code.count >= 10 else { return nil }
            var v = 0
            for ch in code.prefix(10) {
                let d: Int
                switch ch {
                case "1": d = 3
                case "F": d = 1
                case "H": d = 2
                default: d = 0
                }
                v = v * 4 + d
            }
            let raw = ((v & 0xFFFFF) << 4) | (kb & 0xF)
            b[3] = UInt8((raw >> 16) & 0xFF)
            b[4] = UInt8((raw >> 8) & 0xFF)
            b[5] = UInt8(raw & 0xFF)
        } else {
            guard let hex = Int(codeStr.replacingOccurrences(of: " ", with: ""), radix: 16) else { return nil }
            b[3] = UInt8((hex >> 16) & 0xFF)
            b[4] = UInt8((hex >> 8) & 0xFF)
            b[5] = UInt8(hex & 0xFF)
        }
        b += [0xFF, 0xFF, 0xFF, 0xFF, 0xFF]
        return b
    }

    static func recvCount(chip: Int, _ b0: Int, _ b1: Int, _ b2: Int) -> Int {
        if chip == 0 { return ((b0 << 8) | b1) + 1 }
        if chip == 1 { return (((b0 << 16) | (b1 << 8) | b2) >> 4) + 1 }
        return (b0 << 16) | (b1 << 8) | b2
    }

    static func recvCode(chip: Int, _ b0: Int, _ b1: Int, _ b2: Int) -> String {
        if chip == 0 { return tri3((b0 << 8) | b1, 8) }
        if chip == 1 { return base4(((b0 << 16) | (b1 << 8) | b2) >> 4 & 0xFFFFF, 10) }
        return String(format: "%06X", (b0 << 16) | (b1 << 8) | b2)
    }

    static func recvKey(chip: Int, _ b0: Int, _ b1: Int, _ b2: Int) -> String {
        return keyText(decodeKey(chip: chip, byte: b2))
    }
}
