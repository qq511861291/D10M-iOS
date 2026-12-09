import Foundation

/// 从 APK 反编译提取到的指令表（二进制帧，走 FFE1）
struct Cmd {
    let title: String
    let hex: String
    let note: String
}

enum CmdTable {
    static let common: [Cmd] = [
        Cmd(title: "握手确认", hex: "DD010C", note: "0x64 电量帧之后回一条"),
        Cmd(title: "读状态",   hex: "DD010D", note: "收到单字节包后补发"),
        Cmd(title: "开始接收", hex: "DD0102", note: "ReceiveActivity 进入接收态"),
        Cmd(title: "停止接收", hex: "DD0105", note: "退出接收"),
        Cmd(title: "扫描开",   hex: "DD0107", note: "RF 扫描"),
        Cmd(title: "扫描停",   hex: "DD0109", note: "RF 扫描"),
        Cmd(title: "息屏",     hex: "DD0114", note: "回 0x14"),
        Cmd(title: "关机",     hex: "DD0115", note: "回 0x15"),
        Cmd(title: "设置项",   hex: "DD0116", note: "进入设备设置"),
        Cmd(title: "存码列表", hex: "DD01D6", note: "读取已存码"),
        Cmd(title: "版本查询", hex: "DD020B", note: "OTA 前查固件"),
        Cmd(title: "采样率",   hex: "DD0CA4", note: "后接参数"),
        Cmd(title: "查询",     hex: "DD87",   note: "其它查询")
    ]

    static func paramCmd(sub: String, p1: Int, p2: Int, p3: Int) -> String {
        let a = max(0, p1 - 1)
        let b = max(0, p2 - 1)
        let c = max(0, p3 - 1)
        return "DD0C\(sub)\(a)0\(b)0\(c)0"
    }
}
