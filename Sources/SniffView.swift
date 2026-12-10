import SwiftUI

struct SniffView: View {
    @ObservedObject private var ble = BLEManager.shared
    @ObservedObject private var store = CodeStore.shared

    @AppStorage("fm1") private var m1 = 6
    @AppStorage("fm2") private var m2 = 6
    @AppStorage("fm3") private var m3 = 6
    @AppStorage("fm4") private var m4 = 6
    @AppStorage("autoSave") private var autoSave = true

    @State private var receiving = false

    private func freqMenu(_ title: String, _ value: Binding<Int>) -> some View {
        HStack {
            Text(title).font(.subheadline).foregroundColor(.secondary)
            Spacer()
            Picker("", selection: value) {
                Text("关闭").tag(0)
                ForEach(1...CmdTable.moduleFreqs.count, id: \.self) { i in
                    Text("\(CmdTable.moduleFreqs[i - 1])M").tag(i)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
        }
        .padding(.vertical, 7)
        .padding(.horizontal, 10)
        .background(Color(.tertiarySystemGroupedBackground))
        .cornerRadius(10)
    }

    private var startFrame: String {
        CmdTable.startReceive(m1: m1, m2: m2, m3: m3, m4: m4)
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
                        VStack(spacing: 8) {
                            HStack(spacing: 8) {
                                freqMenu("模块 1", $m1)
                                freqMenu("模块 2", $m2)
                            }
                            HStack(spacing: 8) {
                                freqMenu("模块 3", $m3)
                                freqMenu("模块 4", $m4)
                            }
                            HStack(spacing: 8) {
                                Button("全部 433M") { m1 = 6; m2 = 6; m3 = 6; m4 = 6 }
                                    .font(.caption)
                                    .buttonStyle(.bordered)
                                Text("四路可分别设频率，各自独立生效")
                                    .font(.caption2).foregroundColor(.secondary)
                            }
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
                    }

                    Card(title: "接收结果") {
                        if ble.lastCode.isEmpty {
                            Text("暂无接收结果").foregroundColor(.secondary).font(.subheadline)
                        } else {
                            Text(ble.lastCode)
                                .font(.system(size: 13, design: .monospaced))
                                .foregroundColor(.green)
                        }
                        Text("下发帧：\(startFrame)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(.secondary)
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