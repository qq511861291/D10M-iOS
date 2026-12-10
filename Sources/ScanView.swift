import SwiftUI

struct ScanView: View {
    @ObservedObject private var ble = BLEManager.shared
    @AppStorage("pref.showLog") private var showLog = false

    @AppStorage("scanChip") private var chip = 0
    @AppStorage("fm1") private var m1 = 0
    @AppStorage("fm2") private var m2 = 0
    @AppStorage("fm3") private var m3 = 2
    @AppStorage("fm4") private var m4 = 0
    @AppStorage("scanPeriod") private var period = 90
    @AppStorage("scanCount") private var count = 1
    @AppStorage("scanForward") private var forward = true
    @AppStorage("scanK1") private var k1 = 1
    @AppStorage("scanK2") private var k2 = 0
    @AppStorage("scanK3") private var k3 = 0
    @AppStorage("scanK4") private var k4 = 0
    @AppStorage("scanKeyByte") private var keyByte = 0x10

    /// 是否跟随设备扫到的位置（手动输入计数后立即停止跟随）
    @State private var following = false
    @State private var toastText = ""

    private var modules: [Int] { [m1, m2, m3, m4] }
    private var keys: [Int] { [k1, k2, k3, k4] }
    private var chipDef: ChipDef { CmdTable.chip(chip) }
    private var keyText: String { keys.map { CmdTable.keySymbols[$0] }.joined() }

    private var liveAddr: String { CmdTable.addressCode(chip: chip, count: count) }

    /// 本地这一次真正下发出去的键值字节
    private var frameKeyByte: Int {
        chip >= 2 ? keyByte : CmdTable.encodeKey(chip: chip, keys: keys)
    }

    /// 设备回读与本地不一致时的说明
    private var difffText: String {
        var parts: [String] = []
        if ble.devChip != chip { parts.append("芯片 设备=\(CmdTable.chip(ble.devChip).label) 本地=\(chipDef.label)") }
        if ble.devKey != frameKeyByte { parts.append("键值 设备=\(String(format: "%02X", ble.devKey)) 本地=\(String(format: "%02X", frameKeyByte))") }
        if ble.devCount != count { parts.append("计数 设备=\(ble.devCount) 本地=\(count)") }
        return "不一致：" + parts.joined(separator: "，")
    }

    private func frame(_ cmd: String) -> String {
        if chip >= 2 {
            return CmdTable.frameRaw(cmd: cmd, modules: modules, period: period, chip: chip,
                                     direction: forward ? 0 : 1, keyByte: keyByte, count: count)
        }
        return CmdTable.frame(cmd: cmd, modules: modules, period: period, chip: chip,
                              forward: forward, keys: keys, count: count)
    }

    /// 切芯片时套用该芯片的默认周期 / 键值 / 最大计数 / 锁定模块
    struct JumpPoint: Identifiable, Hashable {
        let value: Int
        let title: String
        var id: Int { value }
    }

    private var jumpPoints: [JumpPoint] {
        let maxV = chipDef.maxCount
        var out: [JumpPoint] = [JumpPoint(value: 1, title: "起点")]
        for v in [10000, 100000, 500000, 1000000] where v < maxV {
            out.append(JumpPoint(value: v, title: v >= 10000 ? "\(v / 10000)万" : "\(v)"))
        }
        out.append(JumpPoint(value: maxV, title: maxV >= 10000 ? "\(maxV / 10000)万" : "\(maxV)"))
        return out
    }

    private func pickChip(_ c: ChipDef) {
        chip = c.code
        count = forward ? 1 : c.maxCount
        if !forward { toast("反扫已从终点 \(c.maxCount) 开始") }
    }

    private func toast(_ s: String) {
        toastText = s
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            if toastText == s { toastText = "" }
        }
    }

    private func applyChip(_ c: Int) {
        let d = CmdTable.chip(c)
        period = d.period
        keyByte = d.keyByte
        let k = CmdTable.decodeKey(chip: c, byte: d.keyByte)
        k1 = k[0]; k2 = k[1]; k3 = k[2]; k4 = k[3]
        if let fm = d.forceModules {
            m1 = fm[0]; m2 = fm[1]; m3 = fm[2]; m4 = fm[3]
        }
        count = min(d.maxCount, max(1, count))
    }

    /// 模块1 关闭码候选测试帧：M2 固定 433M，M3/M4 关闭，M1 用传入的候选值
    private func closeCodeTest(_ m1: Int) -> String {
        var f = "DD0CA2"
        f += String(format: "%02X", m1)
        f += "00"                                  // 模块2 = 433M
        f += String(format: "%02X", CmdTable.offCode(2))
        f += String(format: "%02X", CmdTable.offCode(3))
        f += "5A"                                  // 周期 90
        f += String(format: "%02X", CmdTable.chipByte(chip))
        f += "00"
        f += String(format: "%02X", frameKeyByte)
        f += "000001"
        return f
    }

    /// 发码前把设备从「接收 / 上次扫描」状态复位，避免还停在接收态导致串码
    private func prepareDevice(_ then: @escaping () -> Void) {
        ble.sendHex("DD0102")                                   // 停止接收
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { ble.sendHex("DD0105") }   // 停止扫描
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.36) {
            ble.armStateRead()
            ble.sendHex("DD0107")                               // 重新进扫描态
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.62) { then() }
    }

    private func moduleBox(_ title: String, _ value: Binding<Int>, index: Int) -> some View {
        let list = CmdTable.moduleFreqs[index]
        let label = list.first { $0.code == value.wrappedValue }?.label ?? "无"
        return MPSelectBox(label: title, value: label,
                           options: list.map { f in (f.label, { value.wrappedValue = f.code }) })
    }

    private func keyTile(_ name: String, _ value: Binding<Int>) -> some View {
        let active = value.wrappedValue != 0
        return Button {
            value.wrappedValue = (value.wrappedValue + 1) % 4
        } label: {
            HStack(spacing: 6) {
                Text(name).font(.system(size: 14)).foregroundColor(MP.gray)
                Spacer(minLength: 2)
                Text(CmdTable.keySymbols[value.wrappedValue])
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(active ? MP.blue : MP.title)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(active ? MP.fieldBg.opacity(0.7) : MP.card)
            .cornerRadius(8)
            .overlay(RoundedRectangle(cornerRadius: 8)
                .stroke(active ? MP.blue : MP.fieldBorder, lineWidth: active ? 1.4 : 0.8))
        }
        .buttonStyle(.plain)
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 12) {
                    HStack(spacing: 6) {
                        MPTitle(text: "扫描模式")
                        MPPill(text: ble.isConnected ? "在线" : "离线", color: ble.isConnected ? MP.green : MP.gray)
                        Spacer()
                        if let b = ble.battery, b > 0 { MPPill(text: "电量 \(b)%", color: MP.green) }
                        Button("读参") { ble.sendHex("DD010D") }
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(MP.blue)
                    }

                    MPCard {
                        HStack(spacing: 8) {
                            MPSelectBox(label: "芯片", value: chipDef.label,
                                        options: CmdTable.chips.map { c in (c.label, { pickChip(c) }) })
                                .frame(width: 150)
                            Text("\(chipDef.period)μs · 键值 \(String(format: "%02X", chipDef.keyByte))")
                                .font(.system(size: 12, design: .monospaced)).foregroundColor(MP.gray)
                            Spacer()
                            VStack(alignment: .trailing, spacing: 1) {
                                Text(forward ? "正扫" : "反扫")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(forward ? MP.title : MP.blue)
                                Text(forward ? "从 1 往上扫" : "从末尾往前扫")
                                    .font(.system(size: 10)).foregroundColor(MP.gray)
                            }
                            Toggle("", isOn: $forward)
                                .labelsHidden()
                                .toggleStyle(SwitchToggleStyle(tint: MP.blue))
                        }
                        Text(forward
                             ? "正扫：计数从 1 → \(chipDef.maxCount) 递增，地址码从全 0 开始"
                             : "反扫：从最后一位 \(chipDef.maxCount) 往前倒着走，地址码从末尾开始")
                            .font(.system(size: 11)).foregroundColor(MP.gray)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Divider().background(MP.line)
                        HStack(spacing: 8) {
                            moduleBox("模块 1", $m1, index: 0)
                            moduleBox("模块 2", $m2, index: 1)
                        }
                        HStack(spacing: 8) {
                            moduleBox("模块 3", $m3, index: 2)
                            moduleBox("模块 4", $m4, index: 3)
                        }
                        if chipDef.forceModules != nil {
                            Text("该芯片模块由固件固定：303 / 433 / 430 / 418")
                                .font(.system(size: 12)).foregroundColor(MP.gray)
                        }
                    }

                    MPCard {
                        HStack(spacing: 14) {
                            Text("扫描参数").font(.system(size: 17, weight: .bold)).foregroundColor(MP.title)
                            Spacer()
                            Button("保存进度") {
                                ble.sendHex(frame("08"))
                                ble.append(.sys, "保存进度 计数 \(count)")
                            }.font(.system(size: 14)).foregroundColor(MP.blue)
                            Button("备份扫描日志") { ble.sendHex("DD010C") }
                                .font(.system(size: 14)).foregroundColor(MP.blue)
                        }

                        HStack(spacing: 8) {
                            Text("周期").font(.system(size: 15)).foregroundColor(MP.gray)
                            if chip >= 2 {
                                Text("固定").font(.system(size: 11)).foregroundColor(MP.gray)
                                    .padding(.horizontal, 5).padding(.vertical, 2)
                                    .background(MP.fieldBg).cornerRadius(4)
                            }
                            MPFieldBox(text: "\(period)")
                            Text("μs").font(.system(size: 14)).foregroundColor(MP.gray)
                            Spacer()
                            Button { period = max(10, period - 1) } label: {
                                Text("−").font(.system(size: 18, weight: .medium)).foregroundColor(MP.blue)
                                    .frame(width: 42, height: 34).background(MP.fieldBg).cornerRadius(8)
                            }.buttonStyle(.plain)
                            Button { period = min(255, period + 1) } label: {
                                Text("+").font(.system(size: 18, weight: .medium)).foregroundColor(MP.blue)
                                    .frame(width: 42, height: 34).background(MP.fieldBg).cornerRadius(8)
                            }.buttonStyle(.plain)
                        }
                        Slider(value: Binding(get: { Double(period) }, set: { period = Int($0) }),
                               in: 10...255, step: 1).accentColor(MP.blue)

                        Divider().background(MP.line)

                        HStack(spacing: 8) {
                            Text("计数").font(.system(size: 15)).foregroundColor(MP.gray)
                            TextField("", text: Binding(get: { "\(count)" },
                                                        set: {
                                                            following = false
                                                            let digits = $0.filter { $0.isNumber }
                                                            if digits.isEmpty { return }
                                                            if let v = Int(digits) {
                                                                count = min(chipDef.maxCount, max(1, v))
                                                            }
                                                        }))
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.center)
                                .font(.system(size: 17, weight: .medium))
                                .foregroundColor(MP.title)
                                .frame(minWidth: 110)
                                .padding(.vertical, 7)
                                .background(MP.fieldBg)
                                .cornerRadius(8)
                                .overlay(RoundedRectangle(cornerRadius: 8)
                                    .stroke(MP.blue, lineWidth: 1))
                            Spacer()
                            Text("/ \(chipDef.maxCount)")
                                .font(.system(size: 13, design: .monospaced)).foregroundColor(MP.gray)
                        }

                        // 全量程滑杆：1 … 上限，步长按量程自适应（1527 上限 1048576）
                        Slider(value: Binding(get: { Double(min(count, chipDef.maxCount)) },
                                              set: { count = max(1, Int($0.rounded())) }),
                               in: 1...Double(chipDef.maxCount),
                               step: Double(max(1, chipDef.maxCount / 1000)))
                            .accentColor(MP.blue)
                        Text("拖到最右就是上限 \(chipDef.maxCount)")
                            .font(.system(size: 11)).foregroundColor(MP.gray)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        // 大步跳：万级 / 千级
                        if chipDef.maxCount > 9999 {
                            HStack(spacing: 6) {
                                ForEach([-100000, -10000, -1000, 1000, 10000, 100000], id: \.self) { d in
                                    Button {
                                        following = false
                                        count = min(chipDef.maxCount, max(1, count + d))
                                    } label: {
                                        Text(d > 0 ? "+\(d / 1000)k" : "\(d / 1000)k")
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundColor(MP.blue)
                                            .frame(maxWidth: .infinity).padding(.vertical, 8)
                                            .background(MP.fieldBg).cornerRadius(8)
                                    }.buttonStyle(.plain)
                                }
                            }
                        }

                        // 一键定位
                        HStack(spacing: 6) {
                            ForEach(jumpPoints) { p in
                                Button {
                                    following = false
                                    count = min(chipDef.maxCount, max(1, p.value))
                                    toast("已定位到 \(count)")
                                } label: {
                                    Text(p.title)
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundColor(p.value == count ? .white : MP.blue)
                                        .frame(maxWidth: .infinity).padding(.vertical, 9)
                                        .background(p.value == count ? MP.blue : MP.fieldBg)
                                        .cornerRadius(8)
                                }.buttonStyle(.plain)
                            }
                        }

                        HStack(spacing: 8) {
                            ForEach([-10, -1, 1, 10], id: \.self) { d in
                                Button {
                                    following = false
                                    count = min(chipDef.maxCount, max(1, count + d))
                                } label: {
                                    Text(d > 0 ? "+\(d)" : "\(d)")
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundColor(MP.blue)
                                        .frame(maxWidth: .infinity).padding(.vertical, 9)
                                        .background(MP.fieldBg).cornerRadius(9)
                                }.buttonStyle(.plain)
                            }
                        }
                    }

                    MPCard {
                        HStack(spacing: 8) {
                            Text("实时地址码").font(.system(size: 17, weight: .bold)).foregroundColor(MP.title)
                            Spacer()
                            Text("按键值").font(.system(size: 14)).foregroundColor(MP.gray)
                            Text(keyText)
                                .font(.system(size: 15, weight: .semibold, design: .monospaced))
                                .foregroundColor(MP.navy)
                                .padding(.horizontal, 9).padding(.vertical, 4)
                                .background(MP.fieldBg).cornerRadius(6)
                        }
                        Text(liveAddr)
                            .font(.system(size: 22, weight: .bold, design: .monospaced))
                            .foregroundColor(MP.navy)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 11).padding(.horizontal, 12)
                            .background(MP.fieldBg.opacity(0.75))
                            .cornerRadius(9)
                        if ble.scanCounter >= 0 {
                            Text("扫到的位置：计数 \(ble.scanCounter) · \(CmdTable.addressCode(chip: chip, count: ble.scanCounter))（已自动定位）")
                                .font(.system(size: 12, design: .monospaced)).foregroundColor(MP.green)
                        }
                        if chip >= 2 {
                            HStack(spacing: 8) {
                                Text("键值字节").font(.system(size: 14)).foregroundColor(MP.gray)
                                TextField("10", value: Binding(get: { keyByte },
                                                              set: { keyByte = max(0, min(255, $0)) }),
                                          format: .number)
                                    .keyboardType(.numberPad)
                                    .multilineTextAlignment(.center)
                                    .font(.system(size: 16, weight: .semibold, design: .monospaced))
                                    .frame(width: 76)
                                    .padding(.vertical, 6)
                                    .background(MP.fieldBg).cornerRadius(8)
                                Text("(0x\(String(format: "%02X", keyByte)))")
                                    .font(.system(size: 12, design: .monospaced)).foregroundColor(MP.gray)
                                Spacer()
                            }
                        } else {
                            HStack(spacing: 8) {
                                keyTile("K1", $k1)
                                keyTile("K2", $k2)
                                keyTile("K3", $k3)
                                keyTile("K4", $k4)
                            }
                        }
                    }

                    MPCard {
                        HStack(spacing: 8) {
                            MPButton(title: "开始扫描（\(forward ? "正扫" : "反扫")）", style: .primary) {
                                if !forward && count <= 1 {
                                    count = chipDef.maxCount
                                    toast("反扫已自动从终点 \(count) 开始")
                                } else if forward && count >= chipDef.maxCount {
                                    count = 1
                                    toast("正扫已自动从起点 1 开始")
                                }
                                let fA3 = frame("A3")
                                prepareDevice {
                                    ble.sendHex(fA3)
                                }
                                following = true
                                ble.append(.sys, "开始扫描 计数 \(count) → \(liveAddr)")
                            }
                            MPButton(title: "停止扫描") {
                                following = false
                                ble.sendHex("DD0105")
                            }
                        }
                        HStack(spacing: 8) {
                            MPButton(title: "发射该码") {
                                following = false
                                let f = frame("A2")
                                ble.append(.sys, "发射 \(chipDef.label)（芯片字节 \(String(format: "%02X", CmdTable.chipByte(chip)))）计数 \(count) → \(liveAddr)")
                                ble.append(.sys, "只发一次 \(f)，等设备 65 回执")
                                // 与小程序一致：单帧发出等 ACK，不预发 08、不重复连发
                                prepareDevice {
                                    ble.sendHex(f)
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                                        ble.armStateRead()
                                        ble.sendHex("DD0107")
                                    }
                                }
                            }
                            MPButton(title: "保存该组") { ble.sendHex(frame("06")) }
                        }
                    }

                    MPCard {
                        HStack {
                            Text("下发帧").font(.system(size: 15, weight: .semibold)).foregroundColor(MP.title)
                            Spacer()
                            MPPill(text: "实时预览", color: MP.blue)
                        }
                        Text("芯片字节 \(String(format: "%02X", CmdTable.chipByte(chip)))  ·  \(chipDef.label)")
                            .font(.system(size: 12, design: .monospaced)).foregroundColor(MP.blue)
                        Text("A3 \(frame("A3"))")
                            .font(.system(size: 11, design: .monospaced)).foregroundColor(MP.gray)
                        Text("A2 \(frame("A2"))")
                            .font(.system(size: 11, design: .monospaced)).foregroundColor(MP.gray)
                    }

                    MPCard {
                        HStack(spacing: 8) {
                            Text("设备回读").font(.system(size: 15, weight: .semibold)).foregroundColor(MP.title)
                            Spacer()
                            Button("读回") {
                                ble.armStateRead()
                                ble.sendHex("DD0107")
                            }.font(.system(size: 14)).foregroundColor(MP.blue)
                        }
                        if ble.devChip < 0 {
                            Text("点「读回」向设备要一次当前参数（DD0107）")
                                .font(.system(size: 12)).foregroundColor(MP.gray)
                        } else {
                            Text("\(CmdTable.chip(ble.devChip).label) · \(ble.devPeriod)μs · 键值 \(String(format: "%02X", ble.devKey)) · 计数 \(ble.devCount)")
                                .font(.system(size: 13, design: .monospaced)).foregroundColor(MP.navy)
                            Text("地址码 \(CmdTable.addressCode(chip: ble.devChip, count: max(1, ble.devCount)))")
                                .font(.system(size: 13, design: .monospaced)).foregroundColor(MP.navy)
                            let same = ble.devChip == chip && ble.devKey == frameKeyByte && ble.devCount == count
                            Text(same ? "与本地设置一致" : difffText)
                                .font(.system(size: 12)).foregroundColor(same ? MP.green : MP.red)
                        }
                    }

                    MPCard {
                        HStack {
                            Text("最近收到").font(.system(size: 15, weight: .semibold)).foregroundColor(MP.title)
                            Spacer()
                            MPPill(text: "与本页对照", color: MP.blue)
                        }
                        if let sig = ble.lastSignal {
                            Text("\(sig.chipLabel) · \(sig.freqLabel) · \(sig.period)μs · 键值 \(sig.keyStr)")
                                .font(.system(size: 12, design: .monospaced)).foregroundColor(MP.gray)
                            Text(sig.codeStr)
                                .font(.system(size: 19, weight: .bold, design: .monospaced))
                                .foregroundColor(MP.navy)
                            if !ble.lastSignalIsMine {
                                Text("环境信号：不是本次发射的，设备回到接收态后收到的别的遥控器，忽略它。")
                                    .font(.system(size: 12)).foregroundColor(MP.gray)
                                    .fixedSize(horizontal: false, vertical: true)
                            } else if sig.codeStr == liveAddr {
                                Text("与本地地址码一致").font(.system(size: 12)).foregroundColor(MP.green)
                            } else {
                                Text("本地地址码 \(liveAddr)（\(chipDef.label)）")
                                    .font(.system(size: 12, design: .monospaced)).foregroundColor(MP.red)
                            }
                        } else {
                            Text("还没有收到码。去「嗅探信号」接收一次，或发射后让设备回读。")
                                .font(.system(size: 12)).foregroundColor(MP.gray)
                        }
                    }

                    MPCard {
                        HStack {
                            Text("协议自检").font(.system(size: 15, weight: .semibold)).foregroundColor(MP.title)
                            Spacer()
                            MPPill(text: "定点排查", color: MP.green)
                        }
                        Text("下面的按钮不看界面设置，直接发小程序里的原始模板帧。\n点 A 发芯片 00，记录设备发出来的码；再点 B 发芯片 01，记录一次。\n设备出 8 位三态（如 F0110010）= 2262；出 10 位数字 = 1527。")
                            .font(.system(size: 12)).foregroundColor(MP.gray)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 8) {
                            MPButton(title: "自检A 芯片00", style: .secondary) {
                                ble.append(.sys, "自检A → \(CmdTable.templateChip00)")
                                ble.sendHex(CmdTable.templateChip00)
                            }
                            MPButton(title: "自检B 芯片01", style: .secondary) {
                                ble.append(.sys, "自检B → \(CmdTable.templateChip01)")
                                ble.sendHex(CmdTable.templateChip01)
                            }
                        }
                        Divider().background(MP.line)
                        Text("模块1 关闭码实测：模块2 固定 433M，其余关闭，只换模块1 的字节。\n每点一个，看频谱仪 / Remote Master 上 315 有没有消失、只剩 433。哪个值让多余的频率消失，哪个就是真正的关闭码。")
                            .font(.system(size: 12)).foregroundColor(MP.gray)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 6) {
                            ForEach([0x05, 0x06, 0x07, 0x0F, 0xFF], id: \.self) { v in
                                MPButton(title: String(format: "%02X", v), style: .soft, small: true) {
                                    let f = closeCodeTest(v)
                                    ble.append(.sys, "模块测试 模块1=\(String(format: "%02X", v)) → \(f)")
                                    ble.sendHex(f)
                                }
                            }
                        }
                        Text("A \(CmdTable.templateChip00)")
                            .font(.system(size: 10, design: .monospaced)).foregroundColor(MP.gray)
                        Text("B \(CmdTable.templateChip01)")
                            .font(.system(size: 10, design: .monospaced)).foregroundColor(MP.gray)
                    }

                    if showLog {
                        MPCard {
                            LogListView().frame(height: 260)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
            .background(MP.bg)
            .navigationTitle("扫描与发射")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                // 与参考版一致：进扫描页先发 0107 读设备参数，再让设备进扫描态
                if ble.isConnected {
                    ble.sendHex("DD0107")
                    ble.append(.sys, "进入扫描模式 DD0107（读参）")
                }
            }
            .onChange(of: ble.scanCounter) { v in
                if following && v > 0 { count = min(chipDef.maxCount, max(1, v)) }
            }
            .onChange(of: chip) { c in
                following = false
                applyChip(c)
            }
            .onChange(of: forward) { on in
                // 与小程序 onDirectionSwitch 一致
                if !on && count <= 1 {
                    count = chipDef.maxCount
                    toast("反扫已自动从终点 \(count) 开始")
                } else if on && count >= chipDef.maxCount {
                    count = 1
                    toast("正扫已自动从起点 1 开始")
                }
            }
            .overlay(alignment: .bottom) {
                if !toastText.isEmpty {
                    Text(toastText)
                        .font(.system(size: 13)).foregroundColor(.white)
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(Color.black.opacity(0.78))
                        .cornerRadius(10)
                        .padding(.bottom, 24)
                }
            }
        }
        .navigationViewStyle(.stack)
    }
}
