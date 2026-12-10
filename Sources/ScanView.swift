import SwiftUI

struct ScanView: View {
    @ObservedObject private var ble = BLEManager.shared

    @AppStorage("scanChip") private var chip = 0
    @AppStorage("mod1") private var m1 = 1
    @AppStorage("mod2") private var m2 = 1
    @AppStorage("mod3") private var m3 = 1
    @AppStorage("mod4") private var m4 = 1
    @AppStorage("scanPeriod") private var period = 90
    @AppStorage("scanCount") private var count = 89
    @AppStorage("scanForward") private var forward = true

    @State private var addr = "000F001F"
    @State private var k1 = 1
    @State private var k2 = 0
    @State private var k3 = 0
    @State private var k4 = 0

    private var modules: [Int] { [m1, m2, m3, m4] }

    private var keyText: String {
        func s(_ v: Int) -> String { v == 2 ? "F" : "\(v)" }
        return s(k1) + s(k2) + s(k3) + s(k4)
    }

    private func frame(_ code: String) -> String {
        CmdTable.scanFrame(code: code, modules: modules, period: period, count: count,
                           chip: chip, forward: forward, key: keyText)
    }

    private func moduleTile(_ title: String, _ value: Binding<Int>) -> some View {
        Button {
            value.wrappedValue = value.wrappedValue >= 6 ? 1 : value.wrappedValue + 1
        } label: {
            HStack {
                Text(title).font(.subheadline).foregroundColor(.secondary)
                Spacer()
                Text("\(value.wrappedValue)")
                    .font(.system(size: 17, weight: .semibold, design: .monospaced))
                    .foregroundColor(.blue)
            }
            .padding(.vertical, 9)
            .padding(.horizontal, 10)
            .background(Color(.tertiarySystemGroupedBackground))
            .cornerRadius(10)
        }
        .buttonStyle(.plain)
    }


    private func keyTile(_ name: String, _ value: Binding<Int>) -> some View {
        Button {
            value.wrappedValue = (value.wrappedValue + 1) % 3
        } label: {
            HStack {
                Text(name).font(.caption).foregroundColor(.secondary)
                Spacer()
                Text(value.wrappedValue == 2 ? "F" : "\(value.wrappedValue)")
                    .font(.system(size: 17, weight: .semibold, design: .monospaced))
            }
            .padding(.vertical, 9)
            .padding(.horizontal, 10)
            .background(Color(.tertiarySystemGroupedBackground))
            .cornerRadius(9)
        }
        .buttonStyle(.plain)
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
                                Text("2262").tag(0)
                                Text("1527").tag(1)
                            }
                            .labelsHidden()
                            .pickerStyle(.segmented)
                            .frame(width: 130)
                        }
                        Toggle("正扫", isOn: $forward)
                            .font(.subheadline)
                    }

                    Card(title: "模块编号") {
                        VStack(spacing: 8) {
                            HStack(spacing: 8) {
                                moduleTile("模块 1", $m1)
                                moduleTile("模块 2", $m2)
                            }
                            HStack(spacing: 8) {
                                moduleTile("模块 3", $m3)
                                moduleTile("模块 4", $m4)
                            }
                            HStack(spacing: 8) {
                                Button("全部 = 1") { m1 = 1; m2 = 1; m3 = 1; m4 = 1 }
                                    .font(.caption)
                                    .buttonStyle(.bordered)
                                Text("设备只有 1—6 号模块，四个值一致才生效")
                                    .font(.caption2).foregroundColor(.secondary)
                            }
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
                                                      set: { period = Int($0) }), in: 30...255, step: 1)
                        HStack {
                            Text("计数").font(.subheadline).foregroundColor(.secondary)
                            Spacer()
                            TextField("0", value: $count, format: .number)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 90)
                                .textFieldStyle(.roundedBorder)
                            Text("/ 6561").font(.caption).foregroundColor(.secondary)
                        }
                        Slider(value: Binding<Double>(get: { Double(count) },
                                                      set: { count = Int($0) }), in: 0...6561, step: 1)
                        HStack(spacing: 8) {
                            ForEach([-10, -1, 1, 10], id: \.self) { d in
                                Button(d > 0 ? "+\(d)" : "\(d)") {
                                    count = min(6561, max(0, count + d))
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
                        TextField("地址码", text: $addr)
                            .font(.system(size: 16, weight: .semibold, design: .monospaced))
                            .autocapitalization(.allCharacters)
                            .disableAutocorrection(true)
                            .padding(.vertical, 9)
                            .padding(.horizontal, 10)
                            .background(Color(.tertiarySystemGroupedBackground))
                            .cornerRadius(9)
                        if ble.scanCounter >= 0 {
                            Text("设备回报：计数 \(ble.scanCounter) · 地址码 \(ble.scanAddr)")
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundColor(.green)
                        }
                        HStack(spacing: 8) {
                            keyTile("K1", $k1)
                            keyTile("K2", $k2)
                            keyTile("K3", $k3)
                            keyTile("K4", $k4)
                        }
                    }

                    Card {
                        TileButton(title: "开始扫描（\(forward ? "正扫" : "反扫")）", subtitle: nil, filled: true) {
                            ble.sendHex(frame("DD0CA3"))
                        }
                        HStack(spacing: 8) {
                            TileButton(title: "停止扫描", subtitle: nil) { ble.sendHex("DD0105") }
                            TileButton(title: "发射该码", subtitle: nil) { ble.sendHex(frame("DD0CA2")) }
                        }
                        HStack(spacing: 8) {
                            TileButton(title: "保存该组", subtitle: nil) { ble.sendHex(frame("DD0C06")) }
                            TileButton(title: "保存进度", subtitle: nil) { ble.sendHex(frame("DD0C08")) }
                        }
                    }

                    Card(title: "下发帧") {
                        Text(frame("DD0CA3"))
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(.secondary)
                        Text(frame("DD0CA2"))
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(.secondary)
                    }

                    Card {
                        LogListView()
                            .frame(height: 300)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("扫描与发射")
            .navigationBarTitleDisplayMode(.inline)
        }
        .navigationViewStyle(.stack)
    }
}