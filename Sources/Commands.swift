import Foundation

/// 从 APK 反编译提取到的指令表（二进制帧，走 FFE1）
/// 语义已按实际调用点校正：DD0102=停止接收、DD0105=扫描停、DD05A1+参数=开始接收
struct Cmd {
    let title: String
    let hex: String
    let note: String
}

enum CmdTable {
    static let common: [Cmd] = [
        Cmd(title: "开始接收", hex: "DD05A100000000", note: "默认四路都取第 1 个模块"),
        Cmd(title: "停止接收", hex: "DD0102", note: "回到待机，设备回 0x02"),
        Cmd(title: "扫描开",   hex: "DD0107", note: "RFScan 开始扫描"),
        Cmd(title: "扫描停",   hex: "DD0105", note: "RFScan 停止扫描"),
        Cmd(title: "读状态",   hex: "DD010D", note: "握手阶段补发"),
        Cmd(title: "握手确认", hex: "DD010C", note: "0x64 帧之后回一条"),
        Cmd(title: "存码列表", hex: "DD01D6", note: "读取设备里已存的码"),
        Cmd(title: "发射查询", hex: "DD0CA4", note: "ListView 里的发送/查询"),
        Cmd(title: "设置项",   hex: "DD0116", note: "进入设备设置"),
        Cmd(title: "息屏",     hex: "DD0114", note: "设备回 0x14"),
        Cmd(title: "关机",     hex: "DD0115", note: "设备回 0x15"),
        Cmd(title: "版本查询", hex: "DD020B", note: "OTA 前查固件"),
        Cmd(title: "查询",     hex: "DD87",   note: "其它查询")
    ]

    /// 原版拼接：前缀 "DD05A1"+"0"，之后每个模块追加 (编号-1) 再补一个 "0"
    /// 结果每个模块占两字符，形如 "05" "01" "04" "03"
    /// 四路模块可选频率（原版 Spinner 顺序：无,303,310,315,330,350,433,370,390,430,432,418,431,434）
    /// 帧里发的是 (选中项-1)，所以 433M → 5
    static let moduleFreqs = ["303", "310", "315", "330", "350", "433", "370", "390", "430", "432", "418", "431", "434"]

    /// 芯片下拉（原版顺序 8 项）
    static let chips = ["2262", "1527", "1527(不支持)", "23Bit早期", "23Bit后期", "23Bit全部", "61Bit", "无"]

    /// 模块取值：1...13 = 频率表序号+1，0 = 关闭（帧里发 FF）
    static func moduleByte(_ v: Int) -> String {
        v <= 0 ? "FF" : String(format: "%02X", min(13, v) - 1)
    }

    static func startReceive(m1: Int, m2: Int, m3: Int, m4: Int) -> String {
        func two(_ v: Int) -> String { moduleByte(v) }
        return "DD05A1" + two(m1) + two(m2) + two(m3) + two(m4)
    }

    static func paramCmd(sub: String, p1: Int, p2: Int, p3: Int) -> String {
        let a = max(0, p1 - 1)
        let b = max(0, p2 - 1)
        let c = max(0, p3 - 1)
        return "DD0C\(sub)\(a)0\(b)0\(c)0"
    }

    /// 按键值(0/1/F) 打包：2262 每键 2 bit（00=0、01=1、11=F）
    static func keyByte(key: String, chip: Int) -> UInt8 {
        let chars = Array(key.uppercased())
        var v: UInt8 = 0
        for i in 0..<min(4, chars.count) {
            let c = chars[i]
            if chip == 0 {
                if c == "1" { v |= UInt8(0x40 >> (2 * i)) }
                if c == "F" { v |= UInt8(0xC0 >> (2 * i)) }
            } else {
                if c == "1" { v |= UInt8(0x80 >> (2 * i)) }
                if c == "F" { v |= UInt8(0xC0 >> (2 * i)) }
            }
        }
        return v
    }

    /// 扫描/发射帧：DD0CA3=扫描、DD0CA2=发射、DD0C06=保存该组、DD0C08=保存进度
    /// 结构：前缀 + Σ("0"+模块序号) + 周期%02X + "0"+芯片号 + 正反扫 + 键值字节 + 计数3字节
    static func scanFrame(code: String, modules: [Int], period: Int, count: Int,
                          chip: Int, forward: Bool, key: String) -> String {
        var s = code
        for m in modules { s += moduleByte(m) }
        s += String(format: "%02X", period & 0xFF)
        s += "0" + String(chip)
        s += forward ? "00" : "01"
        s += String(format: "%02X", Int(keyByte(key: key, chip: chip)))
        s += String(format: "%02X%02X%02X",
                    (count >> 16) & 0xFF, (count >> 8) & 0xFF, count & 0xFF)
        return s
    }
}
