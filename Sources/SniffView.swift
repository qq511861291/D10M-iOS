import SwiftUI

struct SniffView: View {
    @ObservedObject private var ble = BLEManager.shared

    @AppStorage("mod1") private var m1 = 3
    @AppStorage("mod2") private var m2 = 10
    @AppStorage("mod3") private var m3 = 9
    @AppStorage("mod4") private var m4 = 8
    @AppStorage("autoSave") private var autoSave = true

    @State private var receiving = false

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

    private var startFrame: String {
        CmdTable.startReceive(m1: m1, m2: m2, m3: m3, m4: m4)
    }

    var body: some View {
        NavigationView {
            Form {
                Section(header: HStack {
                    Text("接收频率")
                    Spacer()
                    Text(ble.isConnected ? "在线" : "未连接")
                        .foregroundColor(ble.isConnected ? .green : .secondary)
                }) {
                    freqPicker("模块 1", $m1)
                    freqPicker("模块 2", $m2)
                    freqPicker("模块 3", $m3)
                    freqPicker("模块 4", $m4)
                }

                Section {
                    HStack {
                        Text(receiving ? "接收中" : "已停止接收")
                            .foregroundColor(receiving ? .green : .secondary)
                        Spacer()
                        Text("\(CodeStore.shared.items.count) 条码库").font(.caption).foregroundColor(.secondary)
                    }
                    Toggle("自动保存到手机", isOn: $autoSave)
                    HStack(spacing: 10) {
                        Button(receiving ? "重新开始" : "开始接收") {
                            ble.sendHex(startFrame)
                            receiving = true
                        }
                        .frame(maxWidth: .infinity)
                        .buttonStyle(.borderedProminent)
                        .disabled(!ble.isConnected)

                        Button("停止接收") {
                            ble.sendHex("DD0102")
                            receiving = false
                        }
                        .frame(maxWidth: .infinity)
                        .buttonStyle(.bordered)
                        .disabled(!ble.isConnected)
                    }
                }

                Section(header: Text("接收结果")) {
                    if ble.lastCode.isEmpty {
                        Text("暂无接收结果").foregroundColor(.secondary)
                    } else {
                        Text(ble.lastCode)
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundColor(.green)
                    }
                    Text("下发帧：\(startFrame)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.secondary)
                }

                Section {
                    LogListView()
                        .frame(height: 320)
                }
            }
            .navigationTitle("嗅探信号")
            .navigationBarTitleDisplayMode(.inline)
        }
        .navigationViewStyle(.stack)
    }
}