import SwiftUI

struct ScanView: View {
    @ObservedObject private var ble = BLEManager.shared

    @AppStorage("scanChip") private var chip = 1
    @AppStorage("fm1") private var m1 = 2
    @AppStorage("fm2") private var m2 = 0
    @AppStorage("fm3") private var m3 = 2
    @AppStorage("fm4") private var m4 = 0
    @AppStorage("scanPeriod") private var period = 90
    @AppStorage("scanCount") private var count = 89
    @AppStorage("scanForward") private var forward = true
    @AppStorage("scanK1") private var k1 = 0
    @AppStorage("scanK2") private var k2 = 0
    @AppStorage("scanK3") private var k3 = 0
    @AppStorage("scanK4") private var k4 = 1
    @State private var enteredScanMode = false

    private var modules: [Int] { [m1, m2, m3, m4] }
    private var keys: [Int] { [k1, k2, k3, k4] }
    private var keyText: String { CmdTable.keyText(keys) }
    private var chipDef: ChipDef { CmdTable.chip(chip) }

    /// 大字显示设备回报的实时地址码；还没扫过时退回本机计数
    private var liveAddr: String {
        if ble.scanCounter >= 0 {
            return CmdTable.addressCode(chip: chip, count: ble.scanCounter)
        }
        return CmdTable.addressCode(chip: chip, count: count)
    }

    private func frame(_ cmd: String) -> String {
        CmdTable.frame(cmd: cmd, modules: modules, period: period, chip: chip,
                       forward: forward, keys: keys, count: count)
    }

    private func freqMenu(_ title: String, _ value: Binding<Int>, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption2).foregroundColor(.secondary)
            Picker("", selection: value) {
                ForEach(CmdTable.moduleFreqs[index], id: \.code) { f in
                    Text(f.label).tag(f.code)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.tertiarySystemGroupedBackground))
        .cornerRadius(10)
    }

    private func keyTile(_ name: String, _ value: Binding<Int>) -> some View {
        Button {
            value.wrappedValue = (value.wrappedValue + 1) % 4
        } label: {
            VStack(spacing: 2) {
                Text(name).font(.caption2).foregroundColor(.secondary)
                Text(CmdTable.keySymbols[value.wrappedValue])
                    .font(.system(size: 16, weight: .semibold, design: .monospaced))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .background(Color(.tertiarySystemGroupedBackground))
            .cornerRadius(9)
        }
        .buttonStyle(.plain)
    }

    private func applyChipDefaults() {
        let d = chipDef
        period = d.period
        if count > d.maxCount { count = d.maxCount }
        let k = CmdTable.decodeKey(chip: d.code, byte: d.keyByte)
        k1 = k[0]; k2 = k[1]; k3 = k[2]; k4 = k[3]
        if let fm = d.forceModules {
            m1 = fm[0]; m2 = fm[1]; m3 = fm[2]; m4 = fm[3]
        }
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 12) {
                    Card {
                        HStack {
                            Text("扫描模式").font(.headline)
                            Spacer()
                            Text(ble.isConnected ? "在线" : "未连接")
                                .font(.caption)
                                .foregroundColor(ble.isConnected ? .green : .secondary)
                        }
                        HStack {
                            Text("芯片").font(.subheadline).foregroundColor(.secondary)
                            Spacer()
                            Picker("", selection: $chip) {
                                ForEach(CmdTable.chips, id: \.code) { c in
                                    Text(c.label).tag(c.code)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                        }
                        Toggle("正扫", isOn: $forward)
                            .font(.subheadline)
                        Text("周期 \(period)us · 键值 \(keyText) · 计数上限 \(chipDef.maxCount)")
                            .font(.caption2).foregroundColor(.secondary)
                    }
                    .onChange(of: chip) { _ in applyChipDefaults() }

                    Card(title: "模块频率（四路独立）") {
                        VStack(spacing: 6) {
                            HStack(spacing: 6) {
                                freqMenu("模块 1", $m1, index: 0)
                                freqMenu("模块 2", $m2, index: 1)
                            }
                            HStack(spacing: 6) {
                                freqMenu("模块 3", $m3, index: 2)
                                freqMenu("模块 4", $m4, index: 3)
                            }
                            Text("每路按硬件表选频率，「无」= 该路不工作")
                                .font(.caption2).foregroundColor(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                    Card(title: "扫描参数") {
                        HStack {
                            Text("周期").font(.subheadline).foregroundColor(.secondary)
                            Spacer()
                            TextField("us", value: $period, format: .number)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 70)
                                .textFieldStyle(.roundedBorder)
                            Text("us").font(.caption).foregroundColor(.secondary)
                        }
                        Slider(value: Binding<Double>(get: { Double(period) },
                                                      set: { period = Int($0) }), in: 10...255, step: 1)
                        HStack {
                            Text("计数").font(.subheadline).foregroundColor(.secondary)
                            Spacer()
                            TextField("0", value: $count, format: .number)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 100)
                                .textFieldStyle(.roundedBorder)
                            Text("/ \(chipDef.maxCount)").font(.caption).foregroundColor(.secondary)
                        }
                        Slider(value: Binding<Double>(get: { Double(min(count, 10000)) },
                                                      set: { count = Int($0) }),
                               in: 0...Double(min(chipDef.maxCount, 10000)), step: 1)
                        HStack(spacing: 8) {
                            ForEach([-10, -1, 1, 10], id: \.self) { d in
                                Button(d > 0 ? "+\(d)" : "\(d)") {
                                    count = min(chipDef.maxCount, max(0, count + d))
                                }
                                .font(.subheadline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 7)
                                .background(Color(.tertiarySystemGroupedBackground))
                                .cornerRadius(8)
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Card {
                        HStack {
                            Text("实时地址码").font(.headline)
                            Spacer()
                            Text("按键值 \(keyText)").font(.caption).foregroundColor(.secondary)
                        }
                        Text(liveAddr)
                            .font(.system(size: 20, weight: .semibold, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 9)
                            .padding(.horizontal, 10)
                            .background(Color(.tertiarySystemGroupedBackground))
                            .cornerRadius(9)
                        if ble.scanCounter >= 0 {
                            Text("设备实时：计数 \(ble.scanCounter) · 地址码 \(CmdTable.addressCode(chip: chip, count: ble.scanCounter))")
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundColor(.green)
                        }
                        Text("本机计数 \(count) → 地址码 \(CmdTable.addressCode(chip: chip, count: count))")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(.secondary)
                        HStack(spacing: 8) {
                            keyTile("K1", $k1)
                            keyTile("K2", $k2)
                            keyTile("K3", $k3)
                            keyTile("K4", $k4)
                        }
                    }

                    Card {
                        TileButton(title: "开始扫描（\(forward ? "正扫" : "反扫")）", subtitle: nil, filled: true) {
                            ble.sendHex(frame(forward ? "A3" : "A3"))
                        }
                        HStack(spacing: 8) {
                            TileButton(title: "停止扫描", subtitle: nil) { ble.sendHex("DD0105") }
                            TileButton(title: "发射该码", subtitle: nil) {
                                ble.append(.sys, "发射 计数 \(count) → 地址码 \(liveAddr) / 帧 \(frame("A2"))")
                                ble.sendHex(frame("A2"))
                            }
                        }
                        HStack(spacing: 8) {
                            TileButton(title: "保存该组", subtitle: nil) { ble.sendHex(frame("06")) }
                            TileButton(title: "保存进度", subtitle: nil) { ble.sendHex(frame("08")) }
                        }
                        TileButton(title: "存进度后发射", subtitle: "先落盘当前计数，再发码") {
                            ble.append(.sys, "存进度并发射 计数 \(count) → 地址码 \(liveAddr)")
                            ble.sendHex(frame("08"))
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                                ble.sendHex(frame("A2"))
                            }
                        }
                    }

                    Card(title: "下发帧（实时跟随上面参数）") {
                        Text(frame("A3"))
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(.secondary)
                        Text(frame("A2"))
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(.secondary)
                    }

                    Card {
                        LogListView()
                            .frame(height: 320)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
            .background(Color(.systemGroupedBackground))
            .onAppear {
                if !enteredScanMode {
                    enteredScanMode = true
                    ble.append(.sys, "进入扫描模式 DD0107")
                    ble.sendHex("DD0107")
                }
            }
            .navigationTitle("扫描与发射")
            .navigationBarTitleDisplayMode(.inline)
        }
        .navigationViewStyle(.stack)
    }
}