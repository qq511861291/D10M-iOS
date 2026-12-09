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
        Cmd(title: "开始接收", hex: "DD05A105010403", note: "DD05A1 + 模块位 05/01/04/03"),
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
    static func startReceive(m1: Int, m2: Int, m3: Int, m4: Int) -> String {
        func two(_ v: Int) -> String { String(format: "0%X", max(0, v - 1)) }
        return "DD05A1" + two(m1) + two(m2) + two(m3) + two(m4)
    }

    static func paramCmd(sub: String, p1: Int, p2: Int, p3: Int) -> String {
        let a = max(0, p1 - 1)
        let b = max(0, p2 - 1)
        let c = max(0, p3 - 1)
        return "DD0C\(sub)\(a)0\(b)0\(c)0"
    }
}
