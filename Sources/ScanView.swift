import SwiftUI

struct ScanView: View {
    @ObservedObject private var ble = BLEManager.shared

    @AppStorage("scanChip") private var chip = 0
    @AppStorage("mod1") private var m1 = 3
    @AppStorage("mod2") private var m2 = 10
    @AppStorage("mod3") private var m3 = 9
    @AppStorage("mod4") private var m4 = 8
    @AppStorage("scanPeriod") private var period = 90
    @AppStorage("scanCount") private var count = 89
    @AppStorage("scanForward") private var forward = true

    @State private var addr = "000F001F"
    @State private var k1 = 1
    @State private var k2 = 0
    @State private var k3 = 0
    @State private var k4 = 0

    private var modules: [Int] { [m1, m2, m3, m4] }

    private func frame(_ code: String) -> String {
        CmdTable.scanFrame(code: code, modules: modules, period: period, count: count,
                           chip: chip, forward: forward, addr: keyText)
    }

    private var keyText: String {
        func s(_ v: Int) -> String { v == 2 ? "F" : "\(v)" }
        return s(k1) + s(k2) + s(k3) + s(k4)
    }

    private func freqPicker(_ title: String, _ value: Binding<Int>) -> some View {
        HStack {
            Text(title).font(.subheadline).foregroundColor(.secondary)
            Spacer()
            Picker("", selection: value) {
                ForEach(1...BLEManager.freqNames.count, id: \.self) { i in
                    Text("\(BLEManager.freqNames[i - 1])M").tag(i)
                }
            }
            .pickerStyle(.menu)
        }
    }

    private func keyRow(_ name: String, _ value: Binding<Int>) -> some View {
        Button {
            value.wrappedValue = (value.wrappedValue + 1) % 3
        } label: {
            VStack(spacing: 2) {
                Text(name).font(.caption2).foregroundColor(.secondary)
                Text(value.wrappedValue == 2 ? "F" : "\(value.wrappedValue)")
                    .font(.system(size: 16, weight: .bold, design: .monospaced))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(Color(.secondarySystemBackground))
            .cornerRadius(8)
        }
        .buttonStyle(.plain)
    }

    var body: some View {
        NavigationView {
            Form {
                Section {
                    HStack {
                        Text("芯片")
                        Spacer()
                        Picker("", selection: $chip) {
                            Text("2262").tag(0)
                            Text("1527").tag(1)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 140)
                    }
                    Toggle("正扫", isOn: $forward)
                } header: {
                    HStack {
                        Text("扫描模式")
                        Spacer()
                        Text(ble.isConnected ? "在线" : "未连接").foregroundColor(ble.isConnected ? .green : .secondary)
                    }
                }

                Section(header: Text("模块频率")) {
                    freqPicker("模块 1", $m1)
                    freqPicker("模块 2", $m2)
                    freqPicker("模块 3", $m3)
                    freqPicker("模块 4", $m4)
                }

                Section(header: Text("扫描参数")) {
                    HStack {
                        Text("周期")
                        Spacer()
                        TextField("us", value: $period, format: .number)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 70)
                        Text("us").foregroundColor(.secondary)
                    }
                    Slider(value: Binding<Double>(get: { Double(period) },
                                          set: { period = Int($0) }), in: 30...255, step: 1)
                    HStack {
                        Text("计数")
                        Spacer()
                        TextField("0", value: $count, format: .number)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 90)
                        Text("/ 6561").foregroundColor(.secondary)
                    }
                    Slider(value: Binding<Double>(get: { Double(count) },
                                          set: { count = Int($0) }), in: 0...6561, step: 1)
                    HStack(spacing: 8) {
                        ForEach([-10, -1, 1, 10], id: \.self) { d in
                            Button(d > 0 ? "+\(d)" : "\(d)") {
                                count = min(6561, max(0, count + d))
                            }
                            .buttonStyle(.bordered)
                            .frame(maxWidth: .infinity)
                        }
                    }
                }

                Section(header: HStack {
                    Text("实时地址码")
                    Spacer()
                    Text("按键值 \(keyText)").font(.caption).foregroundColor(.secondary)
                }) {
                    TextField("地址码", text: $addr)
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                        .autocapitalization(.allCharacters)
                        .disableAutocorrection(true)
                    HStack(spacing: 8) {
                        keyRow("K1", $k1)
                        keyRow("K2", $k2)
                        keyRow("K3", $k3)
                        keyRow("K4", $k4)
                    }
                }

                Section {
                    Button("开始扫描（\(forward ? "正扫" : "反扫")）") {
                        ble.sendHex(frame("DD0CA3"))
                    }
                    .frame(maxWidth: .infinity)
                    .buttonStyle(.borderedProminent)
                    .disabled(!ble.isConnected)

                    Button("停止扫描") { ble.sendHex("DD0105") }
                        .frame(maxWidth: .infinity)
                        .buttonStyle(.bordered)
                        .disabled(!ble.isConnected)

                    Button("发射该码") { ble.sendHex(frame("DD0CA2")) }
                        .frame(maxWidth: .infinity)
                        .buttonStyle(.bordered)
                        .disabled(!ble.isConnected)

                    Button("保存该组") { ble.sendHex(frame("DD0C06")) }
                        .frame(maxWidth: .infinity)
                        .buttonStyle(.bordered)
                        .disabled(!ble.isConnected)
                }

                Section(header: Text("下发帧")) {
                    Text(frame("DD0CA3"))
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(.secondary)
                    Text("DD0CA2" + String(frame("DD0CA2").dropFirst(6)))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.secondary)
                }

                Section {
                    LogListView()
                        .frame(height: 260)
                }
            }
            .navigationTitle("扫描与发射")
            .navigationBarTitleDisplayMode(.inline)
        }
        .navigationViewStyle(.stack)
    }
}