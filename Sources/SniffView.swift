import SwiftUI

struct SniffView: View {
    @ObservedObject private var ble = BLEManager.shared
    @ObservedObject private var store = CodeStore.shared

    @AppStorage("fm1") private var m1 = 2
    @AppStorage("fm2") private var m2 = 0
    @AppStorage("fm3") private var m3 = 2
    @AppStorage("fm4") private var m4 = 0
    @AppStorage("autoSave") private var autoSave = true

    @State private var receiving = false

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

    private var startFrame: String {
        CmdTable.startReceive([m1, m2, m3, m4])
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 12) {
                    Card {
                        HStack {
                            Text("接收频率").font(.headline)
                            Spacer()
                            Text(ble.isConnected ? "在线" : "未连接")
                                .font(.caption)
                                .foregroundColor(ble.isConnected ? .green : .secondary)
                        }
                        VStack(spacing: 6) {
                            HStack(spacing: 6) {
                                freqMenu("模块 1", $m1, index: 0)
                                freqMenu("模块 2", $m2, index: 1)
                            }
                            HStack(spacing: 6) {
                                freqMenu("模块 3", $m3, index: 2)
                                freqMenu("模块 4", $m4, index: 3)
                            }
                            Text("每路频率按硬件表可选，「无」= 该路不接收")
                                .font(.caption2).foregroundColor(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                    Card {
                        HStack {
                            Text(receiving ? "接收中" : "已停止接收")
                                .font(.subheadline)
                                .foregroundColor(receiving ? .green : .secondary)
                            Spacer()
                            Text("\(store.items.count) 条码库")
                                .font(.caption).foregroundColor(.secondary)
                        }
                        Toggle("自动保存到手机", isOn: $autoSave)
                            .font(.subheadline)
                        HStack(spacing: 8) {
                            TileButton(title: receiving ? "重新开始" : "开始接收", subtitle: nil, filled: true) {
                                ble.sendHex(startFrame)
                                receiving = true
                            }
                            TileButton(title: "停止接收", subtitle: nil) {
                                ble.sendHex("DD0102")
                                receiving = false
                            }
                        }
                        Text("下发帧：\(startFrame)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(.secondary)
                    }

                    Card(title: "接收结果") {
                        if ble.lastCode.isEmpty {
                            Text("暂无接收结果").foregroundColor(.secondary).font(.subheadline)
                        } else {
                            Text(ble.lastCodeAddr)
                                .font(.system(size: 20, weight: .semibold, design: .monospaced))
                                .foregroundColor(.green)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 8)
                                .padding(.horizontal, 10)
                                .background(Color(.tertiarySystemGroupedBackground))
                                .cornerRadius(9)
                            Text(ble.lastCode)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundColor(.secondary)
                        }
                        if !ble.lastRecord.isEmpty {
                            Text("记录：\(ble.lastRecord)")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundColor(.secondary)
                        }
                    }

                    Card {
                        LogListView()
                            .frame(height: 340)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
            .background(Color(.systemGroupedBackground))
            .onChange(of: ble.deviceState) { s in
                if s.contains("接收") { receiving = true }
                if s.contains("停止") || s.contains("待机") { receiving = false }
            }
            .navigationTitle("嗅探信号")
            .navigationBarTitleDisplayMode(.inline)
        }
        .navigationViewStyle(.stack)
    }
}